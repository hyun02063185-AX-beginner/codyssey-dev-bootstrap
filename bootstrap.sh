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

# Checks the block's content (not only its markers) and repairs it after a backup.
run_step "zsh PATH (~/.zshrc)" "$SCRIPT_DIR/scripts/setup-zsh-path.sh"

run_step "zsh autosuggestions" "$SCRIPT_DIR/scripts/setup-zsh-autosuggestions.sh"

run_step "VS Code extensions" "$SCRIPT_DIR/scripts/setup-vscode.sh"

# Installed once; never updated here (update manually with: herdr update).
run_step "Herdr CLI" "$SCRIPT_DIR/scripts/install-herdr.sh"
run_step "Herdr agent skill" "$SCRIPT_DIR/scripts/setup-herdr-skill.sh"

# Agent Usage plugin (pinned release), its first-run setup, and the sidebar
# rows + keybindings. Never updates an existing install; never starts, stops or
# restarts Herdr. CODYSSEY_SKIP_HERDR_USAGE=1 skips it.
run_step "Herdr Agent Usage" "$SCRIPT_DIR/scripts/install-herdr-agent-usage.sh"

# Terminal design (Neon Contrast; CODYSSEY_TERMINAL_THEME=high-contrast for the other): D2Coding,
# Terminal.app profile, Ghostty config, Herdr colors, Claude Code and Codex themes.
# Changes only what differs; CODYSSEY_SKIP_TERMINAL_THEME=1 skips it.
run_step "Terminal design" "$SCRIPT_DIR/scripts/setup-terminal-theme.sh"

# Sign-in is optional and never counted as a failure.
print -- "\n--- GitHub sign-in ---"
"$SCRIPT_DIR/scripts/setup-gh-auth.sh"

if [[ -z "$from_setup" ]]; then
  print -- "\n--- Verification ---"
  "$SCRIPT_DIR/verify.sh" || ((failures++))
fi

if [[ -z "$from_setup" ]]; then
  print -- ""
  print -- "This script cannot change the PATH of the terminal that ran it."
  print -- "In this terminal, run:  source ~/.zshrc"
  print -- "Then check:             herdr --version"
  print -- "(New terminal windows load ~/.zshrc by themselves.)"
fi

if (( failures == 0 )); then
  ok "Bootstrap complete."
  exit 0
fi

error "Bootstrap completed with $failures failed step(s). Fix the reported issue and run ./bootstrap.sh again."
exit 1
