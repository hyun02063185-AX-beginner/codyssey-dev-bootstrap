#!/bin/zsh
# Start Herdr, or attach to the running Herdr server, from a standalone terminal
# window that wrongly carries HERDR_* variables.
#
#   ./scripts/herdr-standalone.sh            same as: herdr
#   ./scripts/herdr-standalone.sh --session work
#
# Why: when Ghostty itself is started from inside a Herdr pane (for example
# `open -a Ghostty` typed in a pane), the Ghostty app keeps that pane's
# HERDR_ENV=1, HERDR_PANE_ID, HERDR_SOCKET_PATH, ... and every window it opens
# inherits them. `herdr` then stops with "nested herdr is disabled by default".
# The real fix is to quit Ghostty (Cmd+Q) and start it from Finder, Spotlight
# or the Dock. This script is the workaround for a window that is already open.
#
# Safety: it refuses to run inside a real Herdr pane (a herdr process among
# this shell's ancestors), where a nested Herdr would show the session inside
# itself. The variables are removed for this one command only; the shell,
# other windows, the Herdr config (allow_nested stays off) and the running
# server are not changed. HERDR_CONFIG_PATH, if you set one, is kept.

HERDR_INHERITED_VARS=(
  HERDR_ENV HERDR_PANE_ID HERDR_TAB_ID HERDR_WORKSPACE_ID
  HERDR_SOCKET_PATH HERDR_CLIENT_SOCKET_PATH HERDR_SESSION
  HERDR_BIN_PATH HERDR_STARTUP_CWD
)

case "${1:-}" in
  -h|--help) sed -n '2,19p' "${0:A}" | sed 's/^# \{0,1\}//'; exit 0 ;;
esac

# Name of each ancestor process, nearest first (stops at launchd).
herdr_ancestor() {
  local pid=$$ comm
  while (( pid > 1 )); do
    pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
    [[ -n "$pid" ]] || return 1
    comm="$(ps -o comm= -p "$pid" 2>/dev/null)"
    [[ "${${comm##*/}#-}" == herdr ]] && { print -r -- "$pid"; return 0; }
  done
  return 1
}

if ancestor="$(herdr_ancestor)"; then
  print -r -- "[STOP] This shell runs inside a Herdr pane (herdr process $ancestor)."
  print -r -- "       Use this pane as it is, or open a new Herdr tab/pane (Ctrl+b c / Ctrl+b v)."
  print -r -- "       Nothing was changed."
  exit 1
fi

herdr_bin="$HOME/.local/bin/herdr"
[[ -x "$herdr_bin" ]] || herdr_bin="$(whence -p herdr 2>/dev/null)" || {
  print -r -- "[ERROR] herdr not found. Run ./setup.sh (or: source ~/.zshrc)."
  exit 1
}

found=() unset_args=()
for v in $HERDR_INHERITED_VARS; do
  [[ -n "${(P)v+set}" ]] && { found+=("$v"); unset_args+=(-u "$v"); }
done
if (( ${#found} )); then
  print -r -- "[OK] Not a Herdr pane; ignoring inherited ${(j:, :)found} for this command only."
  print -r -- "     Lasting fix: quit Ghostty (Cmd+Q) and start it from Finder, Spotlight or the Dock."
fi
exec env "${unset_args[@]}" "$herdr_bin" "$@"
