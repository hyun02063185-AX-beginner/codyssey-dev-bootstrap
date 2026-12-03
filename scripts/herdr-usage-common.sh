#!/bin/zsh
# Herdr Agent Usage (usagebar plugin): read-only helpers shared by
# install-herdr-agent-usage.sh and verify.sh. Nothing here writes a file.

if [[ -n "${CODYSSEY_HAU_COMMON_LOADED:-}" ]]; then
  return 0
fi
CODYSSEY_HAU_COMMON_LOADED=1

HAU_DIR="${0:A:h}"
source "$HAU_DIR/terminal-theme-common.sh"   # common.sh, TT_HERDR_CONFIG, tt_real_environment

HAU_ID="usagebar"
HAU_REPO="${HERDR_AGENT_USAGE_REPO:-senna-lang/herdr-agent-usage}"
HAU_REF="${HERDR_AGENT_USAGE_REF:-v0.5.26}"
HAU_VERSION="${HAU_REF#v}"
HAU_MIN_HERDR="${HERDR_AGENT_USAGE_MIN_HERDR:-0.7.5}"
HAU_HERDR_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/herdr"
HAU_REGISTRY="$HAU_HERDR_HOME/plugins.json"
HAU_PLUGIN_CONFIG="$HAU_HERDR_HOME/plugins/config/$HAU_ID/config.toml"
HAU_BACKUP_ROOT="$HOME/.codyssey-backups"

# Keybindings from the plugin's docs/LLM-SETUP.md: "key|command|description".
HAU_KEYS=(
  'ctrl+shift+u|usagebar.open-limits|Agent Usage: open limits pane'
  'ctrl+shift+m|usagebar.refresh|Agent Usage: refresh sidebar meters'
)
# Agent layout from docs/LLM-SETUP.md (used only when the table or its rows are absent).
HAU_ROWS_LINES=('rows = [' '  ["state_icon", "$title"],' '  ["agent", "$limit"],' '  ["$context"],' ']')
HAU_SIDEBAR_AGENTS=(claude codex)   # rows_by_agent overrides that are merged

hau_herdr() {
  local bin="$HOME/.local/bin/herdr"
  [[ -x "$bin" ]] || bin="$(command -v herdr 2>/dev/null)" || return 127
  "$bin" "$@"
}
# hau_line N TEXT: line N of TEXT (negative counts from the end). An array is
# built first: ${${(f)x}[1]} would give the first CHARACTER of a one-line x.
hau_line() { local -a l=("${(@f)2}"); print -r -- "${l[$1]}"; }
hau_have_herdr() { [[ -x "$HOME/.local/bin/herdr" ]] || command -v herdr >/dev/null 2>&1; }

# version_ge A B: true when dotted version A >= B
hau_version_ge() {
  local -a a=(${(s:.:)1}) b=(${(s:.:)2}); local i
  for i in 1 2 3; do
    (( ${a[i]:-0} > ${b[i]:-0} )) && return 0
    (( ${a[i]:-0} < ${b[i]:-0} )) && return 1
  done
  return 0
}
hau_herdr_version() { hau_herdr --version 2>/dev/null | awk 'NR == 1 { print $2 }'; }

# A running Herdr server may be contacted only in a normal run (account HOME,
# default config path). Test runs may opt in with CODYSSEY_HERDR_TEST_SERVER=1,
# which only reaches the server of their own temporary HOME (the inherited
# HERDR_* session variables are dropped by install-herdr-agent-usage.sh).
hau_server_allowed() { tt_real_environment || [[ -n "${CODYSSEY_HERDR_TEST_SERVER:-}" ]]; }
hau_server_running() { hau_herdr status server 2>/dev/null | grep -q '^status: running'; }

# `herdr config check` exits 0 even when it reports problems, so the verdict
# is its output: exactly "config: ok". REPLY holds the output.
hau_config_ok() { # file
  REPLY="$(HERDR_CONFIG_PATH="$1" hau_herdr config check 2>&1)"
  [[ "$REPLY" == "config: ok" ]]
}

# hau_json JSON KEYPATH: value at KEYPATH, or nothing (plutil prints its error
# message on stdout, so the output is used only when it succeeded).
hau_json() { local v; v="$(plutil -extract "$2" raw -o - - <<< "$1" 2>/dev/null)" && print -r -- "$v"; }

# --- installed plugin ----------------------------------------------------------
# hau_plugin_read: fills HAU_P (assoc) from `herdr plugin list --json`:
#   found kind owner repo ref commit enabled version root
# Calls herdr only when the plugin registry exists, so nothing is created on a
# machine without plugins.
typeset -gA HAU_P
hau_plugin_read() {
  HAU_P=(found 0)
  [[ -f "$HAU_REGISTRY" ]] || return 0
  local json n i k
  json="$(hau_herdr plugin list --json 2>/dev/null)" || return 1
  n="$(hau_json "$json" result.plugins)" || return 1
  for (( i = 0; i < n; i++ )); do
    [[ "$(hau_json "$json" "result.plugins.$i.plugin_id")" == "$HAU_ID" ]] || continue
    HAU_P[found]=1
    for k in kind:source.kind owner:source.owner repo:source.repo ref:source.requested_ref \
             commit:source.resolved_commit enabled:enabled version:version root:plugin_root; do
      HAU_P[${k%%:*}]="$(hau_json "$json" "result.plugins.$i.${k#*:}")"
    done
    break
  done
  return 0
}

# hau_plugin_binary: first line of `bin/usagebar version`, success only when it ran.
hau_plugin_binary() {
  local bin="${HAU_P[root]}/bin/usagebar" out
  [[ -n "${HAU_P[root]}" && -x "$bin" ]] || { REPLY="missing: ${bin/#$HOME/~}"; return 1; }
  out="$("$bin" version </dev/null 2>/dev/null)" || { REPLY="does not run: ${bin/#$HOME/~}"; return 1; }
  REPLY="$(hau_line 1 "$out")"
  [[ -n "$REPLY" ]]
}

# hau_plugin_state (after hau_plugin_read): sets HAU_STATE and REPLY (detail)
#   none | ok | other-ref | disabled | broken | foreign | local
hau_plugin_state() {
  local src="${HAU_P[kind]}:${HAU_P[owner]}/${HAU_P[repo]}"
  if (( ! ${HAU_P[found]:-0} )); then HAU_STATE=none; REPLY="not installed"; return; fi
  case "${HAU_P[kind]}" in
    local) HAU_STATE=local; REPLY="local link: ${HAU_P[root]/#$HOME/~}"; return ;;
    github) [[ "${HAU_P[owner]}/${HAU_P[repo]}" == "$HAU_REPO" ]] || { HAU_STATE=foreign; REPLY="other source: $src"; return; } ;;
    *) HAU_STATE=foreign; REPLY="other source: ${HAU_P[kind]:-unknown}"; return ;;
  esac
  if [[ "${HAU_P[ref]}" != "$HAU_REF" ]]; then
    HAU_STATE=other-ref; REPLY="github:$HAU_REPO@${HAU_P[ref]:-default branch} (version ${HAU_P[version]})"; return
  fi
  if [[ "${HAU_P[enabled]}" != true ]]; then HAU_STATE=disabled; REPLY="installed but disabled"; return; fi
  if ! hau_plugin_binary; then HAU_STATE=broken; return; fi
  HAU_STATE=ok; REPLY="github:$HAU_REPO@$HAU_REF (version ${HAU_P[version]})"
}

# Status of the newest usagebar.setup run in the plugin log ("" when none).
# Read-only; needs a running server.
hau_last_setup_status() {
  local json n i s=""
  json="$(hau_herdr plugin log list --plugin "$HAU_ID" --limit 50 2>/dev/null)" || return 0
  n="$(hau_json "$json" result.logs)" || return 0
  for (( i = 0; i < n; i++ )); do
    [[ "$(hau_json "$json" "result.logs.$i.action_id")" == setup ]] || continue
    s="$(hau_json "$json" "result.logs.$i.status")"
  done
  print -r -- "$s"
}

# --- Herdr config.toml: sidebar rows and keybindings ---------------------------
_hau_trim() { local s="$1"; s="${s##[[:space:]]#}"; print -r -- "${s%%[[:space:]]#}"; }
# Table name of a header line ("[a.b]" or "[[a.b]]"), or nothing. Only bare
# key names count, so an array row such as `  ["$context"]` is never a header.
_hau_header() {
  local l="${1%%\#*}"
  [[ "$l" =~ '^[[:space:]]*\[\[[[:space:]]*([A-Za-z0-9_.-]+)[[:space:]]*\]\][[:space:]]*$' ]] && { print -r -- "[[$match[1]]]"; return; }
  [[ "$l" =~ '^[[:space:]]*\[[[:space:]]*([A-Za-z0-9_.-]+)[[:space:]]*\][[:space:]]*$' ]] && print -r -- "$match[1]"
}

# _hau_scan VALUE: VALUE starts with "[" (a TOML array of arrays). Sets
#   _hau_rs/_hau_re  start/end offsets of each inner array
#   _hau_rt          string literals of each inner array, separated by \x1e
#   _hau_end         offset of the closing bracket
# Row elements may be inline tables, which may hold arrays and tables of their
# own (a colored token such as { token = "agent", rules = [{ ... }] }); their
# string literals count as tokens of the row. Fails for anything else (arrays
# nested directly in a row, strings at the outer level, unbalanced or
# unterminated values), so such input is never rewritten.
_hau_scan() {
  emulate -L zsh; setopt no_multibyte extended_glob
  local v="$1" c q="" cur="" tok="" esc=0 depth=0 inl=0 i n=${#1}
  _hau_rs=() _hau_re=() _hau_rt=() _hau_end=0
  for (( i = 1; i <= n; i++ )); do
    c="${v[i]}"
    if [[ -n "$q" ]]; then
      if (( esc )); then esc=0; cur+="$c"; continue; fi
      if [[ "$q" == '"' && "$c" == '\' ]]; then esc=1; cur+="$c"; continue; fi
      if [[ "$c" == "$q" ]]; then
        q=""; (( depth >= 2 )) || return 1
        tok+="$cur"$'\x1e'; continue
      fi
      cur+="$c"; continue
    fi
    case "$c" in
      '"'|"'") q="$c"; cur="" ;;
      '#') while (( i < n )) && [[ "${v[i+1]}" != $'\n' ]]; do (( i++ )); done ;;
      # inl counts the brackets and braces opened inside a row's inline tables.
      '[') if (( inl )); then (( inl++ )); continue; fi
           (( depth++ )); (( depth > 2 )) && return 1; (( depth == 2 )) && { _hau_rs+=($i); tok=""; } ;;
      ']') if (( inl )); then (( inl-- )); (( inl )) || return 1; continue; fi
           (( depth == 2 )) && { _hau_re+=($i); _hau_rt+=("$tok"); }
           (( depth-- )); (( depth == 0 )) && { _hau_end=$i; return 0; } ;;
      '{') (( depth >= 2 )) || return 1; (( inl++ )) ;;
      '}') (( inl )) || return 1; (( inl-- )) ;;
    esac
  done
  return 1
}

# _hau_insert_row VALUE AFTER_ROW_INDEX ROW_TEXT -> REPLY (new value)
_hau_insert_row() {
  emulate -L zsh; setopt no_multibyte
  local v="$1" k="$2" row="$3" s e ls indent p n=${#1}
  s=$_hau_rs[k] e=$_hau_re[k]
  ls=$s; while (( ls > 1 )) && [[ "${v[ls-1]}" != $'\n' ]]; do (( ls-- )); done
  indent="${v[ls,s-1]}"; [[ "$indent" == [[:space:]]# ]] || indent="  "
  p=$(( e + 1 )); while (( p <= n )) && [[ "${v[p]}" == [[:blank:]] ]]; do (( p++ )); done
  if [[ "${v[p]}" == ',' ]]; then
    local q=$(( p + 1 )); while (( q <= n )) && [[ "${v[q]}" == [[:blank:]] ]]; do (( q++ )); done
    if (( q > n )) || [[ "${v[q]}" == '#' || "${v[q]}" == $'\n' ]]; then
      while (( q <= n )) && [[ "${v[q]}" != $'\n' ]]; do (( q++ )); done
      REPLY="${v[1,q-1]}"$'\n'"$indent$row,${v[q,-1]}"
    else
      REPLY="${v[1,p]} $row,${v[p+1,-1]}"
    fi
  else
    REPLY="${v[1,e]},"$'\n'"$indent$row${v[e+1,-1]}"
  fi
}

# _hau_merge_value VALUE -> REPLY: adds "$limit" to the row with "agent" and a
# ["$context"] row after it, each only when no $limit*/$context* token exists.
_hau_merge_value() {
  emulate -L zsh; setopt no_multibyte extended_glob
  local v="$1" k agent=0 lrow=0 hl=0 hc=0 e p
  local -a t
  _hau_scan "$v" || return 1
  if (( ${#_hau_rs} == 0 )); then   # empty rows = []: use the documented layout
    local -a r=("${HAU_ROWS_LINES[@]}"); r[1]='['
    REPLY="${(pj:\n:)r}"; return 0
  fi
  for (( k = 1; k <= ${#_hau_rt}; k++ )); do
    t=("${(@ps:\x1e:)_hau_rt[k]}")
    (( ${t[(I)\$limit*]} )) && { hl=1; (( lrow )) || lrow=$k; }
    (( ${t[(I)\$context*]} )) && hc=1
    (( ! agent && ${t[(Ie)agent]} )) && agent=$k
  done
  if (( ! hl )); then
    if (( agent )); then
      e=$_hau_re[agent]; p=$(( e - 1 ))
      while (( p > 0 )) && [[ "${v[p]}" == [[:space:]] ]]; do (( p-- )); done
      case "${v[p]}" in
        '[') v="${v[1,e-1]}\"\$limit\"${v[e,-1]}" ;;
        ',') v="${v[1,p]} \"\$limit\"${v[p+1,-1]}" ;;
        *)   v="${v[1,p]}, \"\$limit\"${v[p+1,-1]}" ;;
      esac
      lrow=$agent
    else
      _hau_insert_row "$v" ${#_hau_rs} '["agent", "$limit"]'; v="$REPLY"
      lrow=$(( ${#_hau_rs} + 1 ))
    fi
    _hau_scan "$v" || return 1
  fi
  if (( ! hc )); then
    _hau_insert_row "$v" "${lrow:-${#_hau_rs}}" '["$context"]'; v="$REPLY"
    _hau_scan "$v" || return 1
  fi
  REPLY="$v"
}

# _hau_merge_key LINES_VAR SECTION KEY: merges the array value of KEY inside
# [SECTION] of the line array named LINES_VAR. Return: 0 merged/unchanged,
# 1 unsupported, 2 key absent.
_hau_merge_key() {
  emulate -L zsh; setopt no_multibyte extended_glob
  local var="$1" sec="$2" key="$3" i h=0 last cur kl=0 text open rest first
  local -a L=("${(@P)var}")
  for (( i = 1; i <= ${#L}; i++ )); do
    cur="$(_hau_header "$L[i]")"
    [[ -n "$cur" ]] || continue
    if (( h )); then last=$(( i - 1 )); break; fi
    [[ "$cur" == "$sec" ]] && h=$i
  done
  (( h )) || return 2
  (( last )) || last=${#L}
  for (( i = h + 1; i <= last; i++ )); do
    [[ "$L[i]" =~ "^[[:space:]]*${key}[[:space:]]*=" ]] && { kl=$i; break; }
  done
  (( kl )) || return 2
  text="${(pj:\n:)L[kl,last]}"
  first="${text%%=*}="; open="${text#*=}"
  [[ "$open" == [[:space:]]#\[* ]] || return 1
  first+="${open%%\[*}"; open="[${open#*\[}"
  _hau_scan "$open" || return 1
  rest="${open[_hau_end+1,-1]}"
  [[ "${${rest%%$'\n'*}%%\#*}" == [[:blank:]]# ]] || return 1
  _hau_merge_value "${open[1,_hau_end]}" || return 1
  text="$first$REPLY$rest"
  L[kl,last]=("${(@ps:\n:)text}")
  set -A "$var" "${L[@]}"
  return 0
}

# hau_plan FILE: computes the merged config without writing. Sets
#   HAU_IN / HAU_OUT        lines before / after
#   HAU_SIDEBAR             ok | change | unsupported
#   HAU_KEY (assoc)         per command: ok | add | custom:<key> | conflict:<owner>
#   HAU_NOTES               human-readable findings
typeset -gA HAU_KEY
hau_plan() {
  emulate -L zsh; setopt extended_glob
  local file="$1" i cur sec name val k nkey ncmd
  HAU_IN=() HAU_OUT=() HAU_NOTES=() HAU_SIDEBAR=ok HAU_KEY=()
  [[ -s "$file" ]] && HAU_IN=("${(@f)$(<"$file")}")
  HAU_OUT=("${HAU_IN[@]}")

  # Sidebar ------------------------------------------------------------------
  local agents=0 rba=0 other=0
  local -a append=()
  cur=""
  for (( i = 1; i <= ${#HAU_IN}; i++ )); do
    sec="$(_hau_header "$HAU_IN[i]")"
    if [[ -n "$sec" ]]; then
      cur="$sec"
      [[ "$sec" == ui.sidebar.agents ]] && (( agents++ ))
      [[ "$sec" == ui.sidebar.agents.rows_by_agent ]] && (( rba++ ))
      continue
    fi
    # Sidebar settings written another way (dotted keys or inline tables).
    name="$(_hau_trim "${${HAU_IN[i]%%\#*}%%=*}")"
    [[ "$HAU_IN[i]" == *=* ]] || continue
    case "$cur:$name" in
      :ui.sidebar|:ui.sidebar.agents*|ui:sidebar|ui:sidebar.agents*|ui.sidebar:agents|ui.sidebar:agents.*|ui.sidebar.agents:rows_by_agent|ui.sidebar.agents:rows_by_agent.*) other=1 ;;
    esac
  done
  if (( agents > 1 || rba > 1 || other )); then
    HAU_SIDEBAR=unsupported
    HAU_NOTES+=("sidebar: [ui.sidebar.agents] is repeated or written as dotted keys/inline tables; not changed")
  elif (( agents == 0 )); then
    HAU_SIDEBAR=change
    HAU_NOTES+=("sidebar: [ui.sidebar.agents] added")
    append+=("" "[ui.sidebar.agents]" "row_gap = 0" "${HAU_ROWS_LINES[@]}")
  else
    local before="${(pj:\n:)HAU_OUT}" rc
    _hau_merge_key HAU_OUT ui.sidebar.agents rows; rc=$?
    if (( rc == 2 )); then
      for (( i = 1; i <= ${#HAU_OUT}; i++ )); do
        [[ "$(_hau_header "$HAU_OUT[i]")" == ui.sidebar.agents ]] && { HAU_OUT[i]=("$HAU_OUT[i]" "${HAU_ROWS_LINES[@]}"); break; }
      done
      HAU_NOTES+=("sidebar: rows added to the existing [ui.sidebar.agents]")
    elif (( rc == 1 )); then
      HAU_SIDEBAR=unsupported; HAU_NOTES+=("sidebar: rows value not understood; not changed")
    fi
    if [[ "$HAU_SIDEBAR" != unsupported ]]; then
      for name in $HAU_SIDEBAR_AGENTS; do
        _hau_merge_key HAU_OUT ui.sidebar.agents.rows_by_agent "$name"; rc=$?
        (( rc == 1 )) && { HAU_SIDEBAR=unsupported; HAU_NOTES+=("sidebar: rows_by_agent.$name not understood; not changed"); }
      done
    fi
    if [[ "$HAU_SIDEBAR" == unsupported ]]; then
      HAU_OUT=("${HAU_IN[@]}")
    elif [[ "${(pj:\n:)HAU_OUT}" != "$before" ]]; then
      HAU_SIDEBAR=change; HAU_NOTES+=('sidebar: $limit/$context merged into existing rows')
    fi
  fi

  # Keybindings ----------------------------------------------------------------
  local -A bound   # normalized key -> owner description
  local -A cmdkey  # usagebar command -> its key
  local blk_key="" blk_cmd="" in_cmd=0
  _hau_flush() { (( in_cmd )) && [[ -n "$blk_key" ]] && { bound[$blk_key]="keys.command ${blk_cmd:-?}"; [[ -n "$blk_cmd" ]] && cmdkey[$blk_cmd]="$blk_key"; }; blk_key="" blk_cmd=""; }
  cur=""
  for (( i = 1; i <= ${#HAU_IN}; i++ )); do
    sec="$(_hau_header "$HAU_IN[i]")"
    if [[ -n "$sec" ]]; then _hau_flush; cur="$sec"; [[ "$sec" == "[[keys.command]]" ]] && in_cmd=1 || in_cmd=0; continue; fi
    [[ "${HAU_IN[i]%%\#*}" =~ '^[[:space:]]*([A-Za-z0-9_.-]+)[[:space:]]*=[[:space:]]*"([^"]*)"' ]] || continue
    name="$match[1]" val="${(L)${match[2]// /}}"
    if (( in_cmd )); then
      [[ "$name" == key ]] && blk_key="$val"
      [[ "$name" == command ]] && blk_cmd="$match[2]"
    elif [[ "$cur" == keys || "$cur" == keys.* ]]; then
      bound[$val]="[$cur] $name"
    fi
  done
  _hau_flush
  for k in $HAU_KEYS; do
    nkey="${k%%|*}" ncmd="${${k#*|}%%|*}"
    if [[ "${cmdkey[$ncmd]}" == "$nkey" ]]; then HAU_KEY[$ncmd]=ok
    elif [[ -n "${cmdkey[$ncmd]}" ]]; then HAU_KEY[$ncmd]="custom:${cmdkey[$ncmd]}"
    elif [[ -n "${bound[$nkey]}" ]]; then HAU_KEY[$ncmd]="conflict:${bound[$nkey]}"
    else
      HAU_KEY[$ncmd]=add
      append+=("" "[[keys.command]]" "key = \"$nkey\"" 'type = "plugin_action"' "command = \"$ncmd\"" "description = \"${k##*|}\"")
    fi
  done

  if (( ${#append} )); then
    (( ${#HAU_OUT} )) || append=("${append[@]:1}")
    [[ ${#HAU_OUT} -gt 0 && -z "${HAU_OUT[-1]//[[:space:]]/}" ]] && append=("${append[@]:1}")
    HAU_OUT+=("${append[@]}")
  fi
}
hau_plan_changes() { [[ "${(pj:\n:)HAU_OUT}" != "${(pj:\n:)HAU_IN}" ]]; }
