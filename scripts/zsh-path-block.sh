#!/bin/zsh
# Codyssey PATH block in ~/.zshrc: definition, analysis and repair plan, plus a
# probe that checks a brand-new zsh. Sourced by setup-zsh-path.sh and verify.sh.
#
# Why a probe: scripts/common.sh puts ~/.volta/bin and ~/.local/bin on PATH for
# the installer process only. A check that inherits that PATH passes even when a
# new terminal cannot find herdr. The probe starts zsh with a clean environment.

ZPB_START='# >>> codyssey-dev-bootstrap >>>'
ZPB_END='# <<< codyssey-dev-bootstrap <<<'

# Current block body. Re-sourcing ~/.zshrc never duplicates entries: both
# directories are removed from PATH first and then put back at the front.
ZPB_BODY=(
  '# Managed by codyssey-dev-bootstrap. Safe to source again (no duplicate PATH entries).'
  'export VOLTA_HOME="$HOME/.volta"'
  'path=("$HOME/.local/bin" "$VOLTA_HOME/bin" "${(@)${(@)path:#$HOME/.local/bin}:#$VOLTA_HOME/bin}")'
  'export PATH'
)

# Lines earlier versions of this block used (v0.1: prepends on every source).
ZPB_LEGACY_VOLTA_HOME='export VOLTA_HOME="$HOME/.volta"'
ZPB_LEGACY_VOLTA_PATH='export PATH="$VOLTA_HOME/bin:$PATH"'
ZPB_LEGACY_LOCAL_PATH='export PATH="$HOME/.local/bin:$PATH"'

# Tools and the directory (under $HOME) each one is installed in.
typeset -gA ZPB_TOOL_DIR
ZPB_TOOL_DIR=(volta .volta/bin node .volta/bin npm .volta/bin codex .volta/bin
              claude .local/bin gh .local/bin herdr .local/bin)
ZPB_TOOLS=(volta node npm codex claude gh herdr)

_zpb_is_own_line() {
  local l="$1"
  [[ -z "${l//[[:space:]]/}" ]] && return 0
  (( ${ZPB_BODY[(Ie)$l]} )) && return 0
  [[ "$l" == "$ZPB_LEGACY_VOLTA_HOME" || "$l" == "$ZPB_LEGACY_VOLTA_PATH" || "$l" == "$ZPB_LEGACY_LOCAL_PATH" ]]
}

# zpb_plan FILE
# Reads FILE (may be missing) and sets:
#   ZPB_IN      original lines
#   ZPB_OUT     lines after repair (identical to ZPB_IN when nothing to do)
#   ZPB_STATE   ok | missing | outdated | incomplete | damaged
#   ZPB_NOTES   human-readable findings
# Only this block's own lines and stray markers are removed. Any other line found
# inside the block is kept, directly below the repaired block. Nothing is written.
zpb_plan() {
  local file="$1"
  ZPB_IN=() ZPB_OUT=() ZPB_NOTES=() ZPB_STATE=ok
  if [[ -s "$file" ]]; then
    ZPB_IN=("${(@f)$(<"$file")}")
  fi
  local n=${#ZPB_IN} i=1 j k blocks=0 damaged=0 placed=0 l
  local -a body extra
  local has_volta=0 has_local=0 current=0
  while (( i <= n )); do
    l="$ZPB_IN[i]"
    if [[ "$l" == "$ZPB_START" ]]; then
      (( blocks++ ))
      body=()
      j=$(( i + 1 ))
      while (( j <= n )) && [[ "$ZPB_IN[j]" != "$ZPB_END" && "$ZPB_IN[j]" != "$ZPB_START" ]]; do
        body+=("$ZPB_IN[j]")
        (( j++ ))
      done
      if (( j <= n )) && [[ "$ZPB_IN[j]" == "$ZPB_END" ]]; then
        i=$(( j + 1 ))
      else
        # No end marker: only the run of our own lines right after the start
        # marker is treated as block content; everything after it is the user's.
        damaged=1
        ZPB_NOTES+=("start marker without end marker (line $i)")
        k=0
        while (( k < ${#body} )) && _zpb_is_own_line "$body[k+1]"; do (( k++ )); done
        body=("${(@)body[1,k]}")
        i=$(( i + 1 + k ))
      fi
      [[ "${(j:\n:)body}" == "${(j:\n:)ZPB_BODY}" ]] && current=1
      extra=()
      for l in "${body[@]}"; do
        [[ "$l" == "$ZPB_LEGACY_VOLTA_PATH" || "$l" == *'$VOLTA_HOME/bin'* ]] && has_volta=1
        [[ "$l" == "$ZPB_LEGACY_LOCAL_PATH" || "$l" == *'$HOME/.local/bin'* ]] && has_local=1
        _zpb_is_own_line "$l" || extra+=("$l")
      done
      if (( ! placed )); then
        ZPB_OUT+=("$ZPB_START" "${ZPB_BODY[@]}" "$ZPB_END")
        placed=1
      fi
      if (( ${#extra} )); then
        damaged=1
        ZPB_NOTES+=("${#extra} non-Codyssey line(s) inside the block kept below it")
        ZPB_OUT+=("${extra[@]}")
      fi
      continue
    fi
    if [[ "$l" == "$ZPB_END" ]]; then
      damaged=1
      ZPB_NOTES+=("end marker without start marker (line $i) removed")
      (( i++ ))
      continue
    fi
    ZPB_OUT+=("$l")
    (( i++ ))
  done

  if (( ! placed )); then
    ZPB_STATE=missing
    ZPB_NOTES+=("no Codyssey PATH block")
    (( ${#ZPB_OUT} )) && [[ -n "$ZPB_OUT[-1]" ]] && ZPB_OUT+=("")
    ZPB_OUT+=("$ZPB_START" "${ZPB_BODY[@]}" "$ZPB_END")
    return 0
  fi
  if (( blocks > 1 )); then
    damaged=1
    ZPB_NOTES+=("$blocks Codyssey PATH blocks; merged into the first one")
  fi
  if (( damaged )); then
    ZPB_STATE=damaged
  elif (( ! has_volta || ! has_local )); then
    ZPB_STATE=incomplete
    (( has_volta )) || ZPB_NOTES+=('block does not add $HOME/.volta/bin')
    (( has_local )) || ZPB_NOTES+=('block does not add $HOME/.local/bin')
  elif (( ! current )) || [[ "${(j:\n:)ZPB_OUT}" != "${(j:\n:)ZPB_IN}" ]]; then
    ZPB_STATE=outdated
    ZPB_NOTES+=("older block format (adds PATH entries again every time ~/.zshrc is sourced)")
  fi
  return 0
}

# zpb_fresh_probe
# Starts a new interactive login zsh (like a new Terminal.app window) with a
# clean environment: only HOME/USER/LOGNAME/TERM/LANG/TMPDIR and the macOS
# default PATH. Nothing from this process (or from common.sh) is inherited.
# Output lines:
#   PATH|<PATH of the new shell>
#   TOOL|<name>|<resolved path or empty>|<exit code of --version or empty>|<first line of its output>
# A tool counts as working only when the exit code is 0 AND there is output.
zpb_fresh_probe() {
  local code='
print -r -- "PATH|$PATH"
for t in '"${ZPB_TOOLS[*]}"'; do
  p="$(whence -p "$t" 2>/dev/null)"; rc=""; v=""
  if [[ -n "$p" ]]; then
    out="$(command "$t" --version </dev/null 2>/dev/null)"; rc=$?
    lines=("${(@f)out}"); v="$lines[1]"
  fi
  print -r -- "TOOL|$t|$p|$rc|$v"
done'
  local -a runner
  # Guard against a ~/.zshrc that waits for input or starts a multiplexer.
  command -v perl >/dev/null 2>&1 && runner=(perl -e 'alarm shift @ARGV; exec @ARGV or die' 60)
  "${runner[@]}" /usr/bin/env -i \
    HOME="$HOME" USER="${USER:-}" LOGNAME="${LOGNAME:-${USER:-}}" SHELL=/bin/zsh \
    TERM=dumb LANG="${LANG:-en_US.UTF-8}" TMPDIR="${TMPDIR:-/tmp}" \
    PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    /bin/zsh -l -i -c "$code" </dev/null 2>/dev/null | grep -E '^(PATH|TOOL)\|'
}

# zpb_tool_ok RC VERSION -> success when --version exited 0 and printed something
zpb_tool_ok() { [[ "$1" == 0 && -n "$2" ]]; }

# zpb_count_entry PATHVALUE DIR -> prints how many times DIR occurs in PATHVALUE
zpb_count_entry() {
  local -a parts=("${(@s/:/)1}")
  print -- ${#${(M)parts:#$2}}
}
