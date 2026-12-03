#!/bin/zsh
# Shared helpers for the Codyssey terminal designs (sourced, not executed).
# Read-only helpers only; changes are made by scripts/setup-terminal-theme.sh.
#
# Design: CODYSSEY_TERMINAL_THEME (neon-contrast | high-contrast), else the one
# the last successful setup applied (TT_THEME_STATE), else neon-contrast.

if [[ -n "${CODYSSEY_TT_COMMON_LOADED:-}" ]]; then
  return 0
fi
CODYSSEY_TT_COMMON_LOADED=1

TT_DIR="${0:A:h}"
source "$TT_DIR/common.sh"
TT_DATA_DIR="$PROJECT_ROOT/terminal"
source "$TT_DIR/apps-common.sh"

TT_THEMES=(neon-contrast high-contrast)
TT_DEFAULT_THEME="neon-contrast"
TT_THEME_STATE="${XDG_CONFIG_HOME:-$HOME/.config}/codyssey-dev-bootstrap/terminal-theme"
TT_THEME_ERROR=""
if [[ -n "${CODYSSEY_TERMINAL_THEME:-}" ]]; then
  TT_THEME="$CODYSSEY_TERMINAL_THEME"; TT_THEME_SOURCE="CODYSSEY_TERMINAL_THEME"
elif [[ -r "$TT_THEME_STATE" ]] && (( ${TT_THEMES[(Ie)$(<"$TT_THEME_STATE")]} )); then
  TT_THEME="$(<"$TT_THEME_STATE")"; TT_THEME_SOURCE="last applied"
else
  TT_THEME="$TT_DEFAULT_THEME"; TT_THEME_SOURCE="default"
fi
if (( ! ${TT_THEMES[(Ie)$TT_THEME]} )); then
  TT_THEME_ERROR="unknown design \"$TT_THEME\" (choose: ${(j:, :)TT_THEMES})"
  TT_THEME="$TT_DEFAULT_THEME"
fi
source "$TT_DATA_DIR/$TT_THEME.env"

TT_FONT_DIR="$HOME/Library/Fonts"
TT_HERDR_CONFIG="${HERDR_CONFIG_PATH:-$HOME/.config/herdr/config.toml}"
TT_CLAUDE_THEME="$HOME/.claude/themes/$CLAUDE_THEME_SLUG.json"
TT_CLAUDE_SETTINGS="$HOME/.claude/settings.json"
TT_GHOSTTY_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config.ghostty"
TT_CODEX_CONFIG="${CODEX_HOME:-$HOME/.codex}/config.toml"
TT_BACKUP_ROOT="$HOME/.codyssey-backups"

# --- fonts -------------------------------------------------------------------
tt_sha256() { shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'; }

# Prints OK, MISSING or MISMATCH for one installed font file.
tt_font_state() {
  local file="$TT_FONT_DIR/$1" want="$2"
  [[ -f "$file" ]] || { print MISSING; return; }
  [[ "$(tt_sha256 "$file")" == "$want" ]] && print OK || print MISMATCH
}

# --- Terminal.app profile ----------------------------------------------------
# Snapshot of Terminal preferences (cfprefsd view, safe while Terminal runs).
tt_terminal_export() { defaults export com.apple.Terminal - 2>/dev/null; }

tt_profile_exists() { # plist profile
  plutil -extract "Window Settings.$2" xml1 -o /dev/null "$1" >/dev/null 2>&1
}

# RRGGBB of an archived NSColor in a profile, or nothing.
tt_profile_color() { # plist profile key
  local b64
  b64="$(plutil -extract "Window Settings.$2.$3" raw -o - "$1" 2>/dev/null)" || return 1
  print -r -- "$b64" | base64 -D 2>/dev/null | plutil -convert xml1 -o - - 2>/dev/null |
    awk '/<key>NSRGB<\/key>/ {f=1; next}
         f { s = s $0; if ($0 ~ /<\/data>/) { gsub(/<\/?data>|[ \t]/, "", s); print s; exit } }' |
    base64 -D 2>/dev/null | tr -d '\0' |
    awk 'NF >= 3 { printf "%02X%02X%02X\n", int($1*255+0.5), int($2*255+0.5), int($3*255+0.5) }'
}

# "<font name> <size>" of a profile, or nothing. The keyed archive holds one
# NSFont: its NSSize and one name string besides the class names.
tt_profile_font() { # plist profile
  plutil -extract "Window Settings.$2.Font" raw -o - "$1" 2>/dev/null | base64 -D 2>/dev/null |
    plutil -convert xml1 -o - - 2>/dev/null |
    awk '/<key>NSSize<\/key>/ { getline; gsub(/<\/?(real|integer)>|[ \t]/, ""); size = $0; next }
         /<string>/ { v = $0; gsub(/<\/?string>|^[ \t]+|[ \t]+$/, "", v)
                      if (v != "$null" && v != "NSKeyedArchiver" && v !~ /^NS(Font|Object)$/ && name == "") name = v }
         END { if (name != "" && size != "") printf "%s %g\n", name, size; else exit 1 }'
}

tt_terminal_default() { defaults read com.apple.Terminal "Default Window Settings" 2>/dev/null; }
tt_terminal_startup() { defaults read com.apple.Terminal "Startup Window Settings" 2>/dev/null; }

# --- Herdr config.toml (plain TOML tables only) ------------------------------
# Value of `key` inside `[section]`, quotes removed, or nothing.
tt_toml_get() { # file section key
  [[ -r "$1" ]] || return 1
  awk -v sec="$2" -v key="$3" '
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_.-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { s = $0; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); cur = s; next }
    cur == sec && $0 ~ "^[ \t]*" key "[ \t]*=" {
      v = $0; sub(/^[^=]*=[ \t]*/, "", v)
      if (substr(v, 1, 1) == "\"") { v = substr(v, 2); v = substr(v, 1, index(v, "\"") - 1) }
      else { sub(/[ \t]*#.*$/, "", v); sub(/[ \t]+$/, "", v) }
      print v; exit
    }' "$1"
}

tt_upper() { print -r -- "${(U)1}"; }

# `herdr config check` exits 0 even when it reports problems; its verdict is
# the output, exactly "config: ok". REPLY holds the output.
tt_herdr_config_ok() { # file
  local bin="$HOME/.local/bin/herdr"
  [[ -x "$bin" ]] || bin="$(command -v herdr 2>/dev/null)" || return 1
  REPLY="$(HERDR_CONFIG_PATH="$1" "$bin" config check 2>&1)"
  [[ "$REPLY" == "config: ok" ]]
}

# --- test isolation ------------------------------------------------------------
# Home directory of the logged-in account (from the user database, not $HOME).
tt_account_home() {
  local name="${USER:-$(id -un)}" dir=""
  [[ "$name" =~ '^[A-Za-z0-9._-]+$' ]] || return 1
  dir="$(eval "print -r -- ~$name" 2>/dev/null)"
  [[ "$dir" == /* ]] || dir="$(dscacheutil -q user -a name "$name" 2>/dev/null | awk '/^dir:/ {print $2; exit}')"
  [[ "$dir" == /* ]] && print -r -- "$dir"
}
# True only for a normal run: $HOME is the account home and no custom Herdr
# config path is set. Test runs with another HOME never touch Terminal.app
# preferences (they belong to the account) or a running Herdr server.
tt_real_environment() {
  local account
  account="$(tt_account_home)" || return 1
  [[ "${HOME:A}" == "${account:A}" && -z "${HERDR_CONFIG_PATH:-}" ]]
}

# --- Herdr keys of every design ---------------------------------------------------
# "<key>=<value>" of [theme.custom] for another design (read in a subshell, so
# the selected design's variables are not touched).
tt_theme_custom_of() { # theme-id
  ( source "$TT_DATA_DIR/$1.env" && print -l -- $HERDR_THEME_CUSTOM )
}
tt_theme_agent_token_of() { # theme-id
  ( source "$TT_DATA_DIR/$1.env" && print -r -- "$HERDR_AGENT_TOKEN" )
}

# --- Herdr sidebar agent token -------------------------------------------------------
# tt_sidebar_rows FILE: finds `rows = [ ... ]` inside [ui.sidebar.agents]. Sets
# TT_ROWS_FROM / TT_ROWS_TO (line numbers) and TT_ROWS_TEXT. Fails when there
# is no such value or its brackets do not close.
tt_sidebar_rows() {
  emulate -L zsh; setopt extended_glob
  local -a L; local i sec="" from=0 depth=0 c q="" esc=0 j line
  TT_ROWS_FROM=0 TT_ROWS_TO=0 TT_ROWS_TEXT=""
  [[ -r "$1" ]] || return 1
  L=("${(@f)$(<"$1")}")
  for (( i = 1; i <= ${#L}; i++ )); do
    line="$L[i]"
    if (( ! from )); then
      if [[ "${line%%\#*}" =~ '^[[:space:]]*\[\[?[[:space:]]*([A-Za-z0-9_.-]+)[[:space:]]*\]\]?[[:space:]]*$' ]]; then
        sec="$match[1]"; continue
      fi
      [[ "$sec" == ui.sidebar.agents && "$line" == [[:space:]]#rows[[:space:]]#=* ]] || continue
      from=$i; line="${line#*=}"
    fi
    for (( j = 1; j <= ${#line}; j++ )); do
      c="${line[j]}"
      if [[ -n "$q" ]]; then
        if (( esc )); then esc=0; elif [[ "$q" == '"' && "$c" == '\' ]]; then esc=1; elif [[ "$c" == "$q" ]]; then q=""; fi
        continue
      fi
      case "$c" in
        '"'|"'") q="$c" ;;
        '#') break ;;
        '['|'{') (( depth++ )) ;;
        ']'|'}') (( depth-- )); (( depth == 0 )) && { TT_ROWS_FROM=$from TT_ROWS_TO=$i; TT_ROWS_TEXT="${(pj:\n:)L[from,i]}"; return 0; } ;;
      esac
    done
  done
  return 1
}
# Plain "agent" token as an array element (not `token = "agent"` inside a table).
TT_PLAIN_AGENT_RE='([[,][[:space:]]*)"agent"([[:space:]]*[],])'
# tt_agent_token_state FILE: prints colored | plain | other | none
#   colored = this design's HERDR_AGENT_TOKEN is in the rows (for a design without
#   per-agent colors: the plain "agent" token is).
tt_agent_token_state() {
  tt_sidebar_rows "$1" || { print none; return; }
  if [[ -n "$HERDR_AGENT_TOKEN" && "$TT_ROWS_TEXT" == *"$HERDR_AGENT_TOKEN"* ]]; then print colored
  elif [[ "$TT_ROWS_TEXT" =~ $TT_PLAIN_AGENT_RE ]]; then print plain
  else print other
  fi
}

# --- Ghostty -------------------------------------------------------------------------
tt_ghostty_bin() {
  local app
  app="$(find_app Ghostty)" || return 1
  [[ -x "$app/Contents/MacOS/ghostty" ]] && print -r -- "$app/Contents/MacOS/ghostty"
}
# Managed entries of the design's Ghostty file, one per line: "<id>|<key>|<value>"
# (id = key, or palette:<index> for palette lines).
tt_ghostty_entries() {
  awk -F'=' '
    /^[ \t]*(#|$)/ { next }
    { key = $1; gsub(/[ \t]/, "", key); val = substr($0, index($0, "=") + 1); sub(/^[ \t]+/, "", val); sub(/[ \t]+$/, "", val)
      id = key
      if (key == "palette") { idx = val; sub(/[ \t]*=.*$/, "", idx); id = "palette:" idx }
      print id "|" key "|" val }' "$TT_DATA_DIR/$GHOSTTY_CONFIG_FILE"
}
# Last value set for <id> in a Ghostty config file (the one Ghostty uses), or nothing.
tt_ghostty_file_value() { # file id
  [[ -r "$1" ]] || return 1
  awk -v id="$2" '
    /^[ \t]*(#|$)/ { next }
    { key = $0; sub(/[ \t]*=.*$/, "", key); gsub(/[ \t]/, "", key); val = substr($0, index($0, "=") + 1); sub(/^[ \t]+/, "", val); sub(/[ \t]+$/, "", val)
      cur = key
      if (key == "palette") { idx = val; sub(/[ \t]*=.*$/, "", idx); cur = "palette:" idx }
      if (cur == id) { found = 1; last = val } }
    END { if (found) print last; else exit 1 }' "$1"
}
# Values Ghostty really uses, after every config file it reads (needs the app).
# Keys left at their default are not printed by +show-config; the default list
# fills them in. Prints "key = value" lines.
tt_ghostty_effective() {
  local bin
  bin="$(tt_ghostty_bin)" || return 1
  { "$bin" +show-config 2>/dev/null; print -- "#defaults"; "$bin" +show-config --default 2>/dev/null; } |
    awk '/^#defaults$/ { d = 1; next }
         /^[ \t]*(#|$)/ { next }
         { key = $0; sub(/[ \t]*=.*$/, "", key); val = substr($0, index($0, "=") + 1); sub(/^[ \t]+/, "", val)
           id = key; if (key == "palette") { idx = val; sub(/=.*$/, "", idx); id = "palette:" idx }
           if (!d) { seen[id] = 1; print id "|" val } else if (!(id in seen)) { seen[id] = 1; print id "|" val } }'
}
# Managed Ghostty entries whose effective value differs, one per line
# ("<id> <got> (expected <want>)"). Needs the app; fails without it.
tt_ghostty_effective_mismatches() {
  local eff line id want got
  eff="$(tt_ghostty_effective)" || return 1
  for line in ${(f)"$(tt_ghostty_entries)"}; do
    id="${line%%|*}"; want="${line##*|}"
    got="$(awk -F'|' -v id="$id" '$1 == id { print substr($0, length(id) + 2); exit }' <<< "$eff")"
    [[ "${(L)got}" == "${(L)want}" ]] || print -r -- "$id ${got:-unset} (expected $want)"
  done
  return 0
}

# --- Claude Code / Codex selection --------------------------------------------------
# plutil prints its error message on stdout, so the output counts only on success.
tt_claude_selected() { local v; v="$(plutil -extract theme raw -o - "$TT_CLAUDE_SETTINGS" 2>/dev/null)" && print -r -- "$v"; }
# A selection setup may change: none, or one of the Codyssey themes.
tt_claude_selection_ours() { [[ -z "$1" || "$1" == custom:codyssey-* ]]; }
tt_codex_theme() { tt_toml_get "$TT_CODEX_CONFIG" tui theme; }
