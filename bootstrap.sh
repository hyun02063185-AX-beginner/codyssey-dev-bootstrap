#!/bin/zsh

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/scripts/common.sh"

print -- "=== Codyssey Dev Bootstrap ==="
print -- "This script only uses your home directory. It never uses sudo or Homebrew."

# setup.sh runs the system check and verification itself; skip them here then.
from_setup="${CODYSSEY_FROM_SETUP:-}"

failures=0
run_step() {
  local label="$1"
  local script="$2"
  print -- "\n--- $label ---"
  if "$script"; then
    return 0
  fi
  error "$label did not complete. See the message above."
  ((failures++))
}

[[ -n "$from_setup" ]] || run_step "System checks" "$SCRIPT_DIR/scripts/system-check.sh"
run_step "Volta" "$SCRIPT_DIR/scripts/install-volta.sh"
run_step "Node.js" "$SCRIPT_DIR/scripts/install-node.sh"
run_step "Codex CLI" "$SCRIPT_DIR/scripts/install-codex.sh"
run_step "Claude Code" "$SCRIPT_DIR/scripts/install-claude.sh"
run_step "GitHub CLI" "$SCRIPT_DIR/scripts/install-gh.sh"

print -- "\n--- zsh configuration ---"
zshrc="$HOME/.zshrc"
start_marker="# >>> codyssey-dev-bootstrap >>>"
end_marker="# <<< codyssey-dev-bootstrap <<<"
if [[ -f "$zshrc" ]] && grep -Fqx "$start_marker" "$zshrc" && grep -Fqx "$end_marker" "$zshrc"; then
  skip "Existing Codyssey PATH block kept in $zshrc"
else
  {
    print -- ""
    print -- "$start_marker"
    print -- 'export VOLTA_HOME="$HOME/.volta"'
    print -- 'export PATH="$VOLTA_HOME/bin:$PATH"'
    print -- 'export PATH="$HOME/.local/bin:$PATH"'
    print -- "$end_marker"
  } >> "$zshrc"
  ok "Added Codyssey PATH block to $zshrc"
fi

run_step "zsh autosuggestions" "$SCRIPT_DIR/scripts/setup-zsh-autosuggestions.sh"

run_step "VS Code extensions" "$SCRIPT_DIR/scripts/setup-vscode.sh"

# Installed once; never updated here (update manually with: herdr update).
run_step "Herdr CLI" "$SCRIPT_DIR/scripts/install-herdr.sh"
run_step "Herdr agent skill" "$SCRIPT_DIR/scripts/setup-herdr-skill.sh"

# Terminal design (D2Coding, Terminal.app profile, Herdr colors, Claude theme file).
# Changes only what differs; CODYSSEY_SKIP_TERMINAL_THEME=1 skips it.
run_step "Terminal design (High Contrast)" "$SCRIPT_DIR/scripts/setup-terminal-theme.sh"

# Sign-in is optional and never counted as a failure.
print -- "\n--- GitHub sign-in ---"
"$SCRIPT_DIR/scripts/setup-gh-auth.sh"

if [[ -z "$from_setup" ]]; then
  print -- "\n--- Verification ---"
  "$SCRIPT_DIR/verify.sh" || ((failures++))
fi

if (( failures == 0 )); then
  ok "Bootstrap complete. Open a new terminal to load .zshrc automatically."
  exit 0
fi

error "Bootstrap completed with $failures failed step(s). Fix the reported issue and run ./bootstrap.sh again."
exit 1
