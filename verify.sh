#!/bin/zsh

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/scripts/common.sh"
source "$SCRIPT_DIR/scripts/apps-common.sh"

status_failures=0
report() {
  local label="$1"
  local value="$2"
  local result="$3"
  printf '  %-18s %-28s [%s]\n' "$label" "$value" "$result"
  [[ "$result" == "OK" ]] || ((status_failures++))
}

version_or_missing() {
  command_version "$1" "${2:---version}" || print -- "not found"
}

print -- "=== Codyssey Dev Environment ==="
print -- ""
print -- "System"
macos_version="$(sw_vers -productVersion 2>/dev/null || print 'not macOS')"
[[ "$(uname -s)" == "Darwin" ]] && system_status="OK" || system_status="MISSING"
report "macOS" "$macos_version" "$system_status"
report "Architecture" "$(uname -m)" "OK"

print -- ""
print -- "Core"
for entry in 'Git:git:--version' 'curl:curl:--version' 'VS Code:code:--version'; do
  parts=(${(s/:/)entry})
  value="$(version_or_missing "$parts[2]" "$parts[3]")"
  [[ "$value" == "not found" ]] && result="MISSING" || result="OK"
  report "$parts[1]" "$value" "$result"
done

print -- ""
print -- "Runtime"
for entry in 'Volta:volta:--version' 'Node:node:--version' 'npm:npm:--version'; do
  parts=(${(s/:/)entry})
  value="$(version_or_missing "$parts[2]" "$parts[3]")"
  [[ "$value" == "not found" ]] && result="MISSING" || result="OK"
  report "$parts[1]" "$value" "$result"
done

print -- ""
print -- "AI"
for entry in 'Codex:codex:--version' 'Claude:claude:--version' 'GitHub CLI:gh:--version'; do
  parts=(${(s/:/)entry})
  value="$(version_or_missing "$parts[2]" "$parts[3]")"
  [[ "$value" == "not found" ]] && result="MISSING" || result="OK"
  report "$parts[1]" "$value" "$result"
done

print -- ""
print -- "Executables"
for executable in volta node npm codex claude gh; do
  executable_path="$(command -v "$executable" 2>/dev/null || print -- 'not found')"
  [[ "$executable_path" == "not found" ]] && result="MISSING" || result="OK"
  report "$executable" "$executable_path" "$result"
done

print -- ""
print -- "PATH"
path_contains "$VOLTA_HOME/bin" && report "Volta bin" "$VOLTA_HOME/bin" "OK" || report "Volta bin" "$VOLTA_HOME/bin" "MISSING"
path_contains "$HOME/.local/bin" && report "Local bin" "$HOME/.local/bin" "OK" || report "Local bin" "$HOME/.local/bin" "MISSING"

print -- ""
print -- "Shell UX"
autosuggestions_file="$HOME/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh"
if [[ ! -r "$autosuggestions_file" ]]; then
  report "zsh autosuggestions" "missing at $autosuggestions_file" "MISSING"
elif zsh -ic 'typeset -f _zsh_autosuggest_start >/dev/null 2>&1' >/dev/null 2>&1; then
  report "zsh autosuggestions" "$autosuggestions_file" "OK"
else
  report "zsh autosuggestions" "installed at $autosuggestions_file but not loaded" "MISSING"
fi

if zsh -ic 'typeset -f compinit >/dev/null 2>&1 && typeset -f _main_complete >/dev/null 2>&1' >/dev/null 2>&1; then
  report "zsh completion" "compinit + _main_complete" "OK"
else
  report "zsh completion" "compinit is not initialized in a new zsh session" "MISSING"
fi

print -- ""
print -- "Herdr"
herdr_bin="$HOME/.local/bin/herdr"
herdr_version=""
[[ -x "$herdr_bin" ]] && herdr_version="$("$herdr_bin" --version 2>/dev/null | head -n 1)"
if [[ -n "$herdr_version" ]]; then
  report "CLI" "runs" "OK"
  report "CLI version" "$herdr_version" "OK"
else
  report "CLI" "not found or does not run" "MISSING"
  report "CLI version" "not found" "MISSING"
fi
herdr_path="$(command -v herdr 2>/dev/null || print -- 'not found')"
[[ "$herdr_path" == "$herdr_bin" ]] && result="OK" || result="MISSING"
report "CLI path" "${herdr_path/#$HOME/~}" "$result"
for entry in "Codex skill:$HOME/.agents/skills/herdr" "Claude Code skill:$HOME/.claude/skills/herdr"; do
  skill_file="${entry#*:}/SKILL.md"
  if [[ -r "$skill_file" ]] && grep -Eq '^name:[[:space:]]*"?herdr"?[[:space:]]*$' "$skill_file"; then
    report "${entry%%:*}" "${skill_file/#$HOME/~}" "OK"
  else
    report "${entry%%:*}" "missing: ${skill_file/#$HOME/~}" "MISSING"
  fi
done

print -- ""
# Sign-in state is reported but never counted as a failure.
print -- "GitHub (sign-in optional)"
if ! command -v gh >/dev/null 2>&1; then
  printf '  %-18s %-28s [%s]\n' "gh auth" "GitHub CLI not installed" "MANUAL"
elif gh auth status --hostname github.com >/dev/null 2>&1; then
  account="$(gh auth status --hostname github.com 2>/dev/null | sed -n 's/.*Logged in to github.com account \([^ ]*\).*/\1/p' | head -n 1)"
  printf '  %-18s %-28s [%s]\n' "gh auth" "signed in as $account" "OK"
  if git config --global --get-all credential.https://github.com.helper 2>/dev/null | grep -q 'gh auth git-credential'; then
    printf '  %-18s %-28s [%s]\n' "git HTTPS auth" "via gh (gh auth setup-git)" "OK"
  else
    printf '  %-18s %-28s [%s]\n' "git HTTPS auth" "not using gh; run: gh auth setup-git" "WARN"
  fi
else
  printf '  %-18s %-28s [%s]\n' "gh auth" "not signed in; run: gh auth login --web" "MANUAL"
fi
print -- "  (an HTTP 403 on GitHub API writes usually means the account or token lacks"
print -- "   access to that repository or organization, not a broken install)"

print -- ""
print -- "VS Code Extensions"
if command -v code >/dev/null 2>&1; then
  extensions="$(code --list-extensions 2>/dev/null)"
  for extension in openai.chatgpt anthropic.claude-code; do
    if print -r -- "$extensions" | grep -Fxiq "$extension"; then
      report "$extension" "installed" "OK"
    else
      report "$extension" "not installed" "MISSING"
    fi
  done
else
  report "VS Code extensions" "code CLI not found" "MISSING"
fi

print -- ""
# Standalone: every app is optional. setup.sh sets CODYSSEY_REQUIRED_APPS to the
# apps it installs, so a missing or unverified one becomes a failure there.
required_apps=(${=CODYSSEY_REQUIRED_APPS:-})
print -- "Desktop Apps"
for app in ChatGPT Claude Discord; do
  if app_path="$(find_app "$app")"; then
    if app_check "$app_path" "$app"; then
      report "$app" "$REPLY  $app_path" "OK"
    elif (( ${required_apps[(Ie)$app]} )); then
      report "$app" "$app_path: $REPLY" "FAIL"
    else
      printf '  %-18s %-28s [%s]\n' "$app" "$app_path: $REPLY" "WARN"
    fi
  elif (( ${required_apps[(Ie)$app]} )); then
    report "$app" "not installed" "FAIL"
  else
    printf '  %-18s %-28s [%s]\n' "$app" "not installed: ${APP_DOWNLOAD_PAGE[$app]}" "OPTIONAL / MANUAL"
  fi
done
print -- "  (bundle, signature and Gatekeeper checked; GUI launch and sign-in are not verified)"

print -- ""
if (( status_failures == 0 )); then
  ok "Environment verification passed."
  exit 0
fi
error "Environment verification found $status_failures issue(s)."
exit 1
