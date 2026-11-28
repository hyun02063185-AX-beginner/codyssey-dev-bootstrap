#!/bin/zsh
# Herdr agent skill for Codex and Claude Code (global scope), installed with the
# skills CLI from github.com/herdrdev/herdr. Only the "herdr" skill is added;
# other skills and agent settings are left as they are.

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/common.sh"

# Global skill locations used by `skills add -g`:
#   Codex       reads ~/.agents/skills directly.
#   Claude Code reads ~/.claude/skills (a link to the ~/.agents/skills copy).
codex_skill_dir="$HOME/.agents/skills/herdr"
claude_skill_dir="$HOME/.claude/skills/herdr"

skill_ok() {
  [[ -r "$1/SKILL.md" ]] && grep -Eq '^name:[[:space:]]*"?herdr"?[[:space:]]*$' "$1/SKILL.md"
}

if skill_ok "$codex_skill_dir" && skill_ok "$claude_skill_dir"; then
  skip "Herdr skill already installed for Codex ($codex_skill_dir) and Claude Code ($claude_skill_dir)"
  exit 0
fi

# Never overwrite a folder of the same name that is not a Herdr skill.
for dir in "$codex_skill_dir" "$claude_skill_dir"; do
  if [[ -e "$dir" || -L "$dir" ]] && ! skill_ok "$dir"; then
    error "$dir exists but is not a Herdr skill; inspect it. It was not replaced."
    exit 1
  fi
done

if ! command -v npx >/dev/null 2>&1; then
  error "npx is unavailable; install Node.js first."
  exit 1
fi

install "Herdr skill (herdrdev/herdr) globally for Codex and Claude Code"
if ! npx --yes skills add herdrdev/herdr --skill herdr -g -a codex -a claude-code -y; then
  error "Herdr skill installation failed; see the message above."
  exit 1
fi

failed=0
for entry in "Codex:$codex_skill_dir" "Claude Code:$claude_skill_dir"; do
  if skill_ok "${entry#*:}"; then
    ok "Herdr skill available for ${entry%%:*}: ${entry#*:}"
  else
    error "Herdr skill is missing for ${entry%%:*} at ${entry#*:}/SKILL.md"
    failed=1
  fi
done
exit $failed
