#!/bin/zsh

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/scripts/common.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  print -- "Usage: ./cleanup.sh"
  print -- "v0.1 is advisory only: it does not delete files, tokens, or login sessions."
  exit 0
fi

print -- "=== Codyssey Cleanup Guidance (no files deleted) ==="
print -- ""
print -- "User-managed installation locations:"
print -- "  Volta / Node / npm tools: $HOME/.volta"
print -- "  Claude Code:             $HOME/.local/bin/claude"
print -- "  GitHub CLI:              $HOME/.local/bin/gh -> $HOME/.local/share/gh"
print -- "  Herdr CLI:               $HOME/.local/bin/herdr (config/sessions: $HOME/.config/herdr)"
print -- "  Herdr agent skill:       $HOME/.agents/skills/herdr (+ $HOME/.claude/skills/herdr)"
print -- "  Herdr Agent Usage:       herdr plugin list (config: $HOME/.config/herdr/plugins/config/usagebar)"
print -- "  Desktop apps:            $HOME/Applications"
print -- "  Ghostty:                 $HOME/Applications/Ghostty.app (config: $HOME/.config/ghostty/config.ghostty)"
print -- "  Terminal design backups: $HOME/.codyssey-backups (undo: ./scripts/setup-terminal-theme.sh restore)"
print -- "  zsh PATH block:          $HOME/.zshrc"
print -- ""
print -- "Before leaving a shared Mac:"
print -- "  - Sign out of GitHub CLI (removes its keychain token): gh auth logout --hostname github.com"
print -- "  - Review Git authentication with: git config --global --list"
print -- "  - Sign out of Codex and Claude Code if you no longer need the session."
print -- "  - Herdr sessions keep running after the terminal closes. Save your work, then stop them:"
print -- "      herdr server stop      (not run automatically: it ends every running Herdr pane/agent)"
print -- "    Closing Ghostty or detaching (Ctrl+b then q) does NOT stop them."
print -- "  - Review browser and VS Code account sessions, then sign out where appropriate."
print -- "  - Do not share API keys, tokens, passwords, cookies, or credential files."
print -- ""
warn "v0.1 intentionally performs no automatic deletion. Remove personal data manually only after confirming the target."
