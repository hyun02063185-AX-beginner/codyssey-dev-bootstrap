#!/bin/zsh

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/scripts/common.sh"
source "$SCRIPT_DIR/scripts/apps-common.sh"
source "$SCRIPT_DIR/scripts/terminal-theme-common.sh"
source "$SCRIPT_DIR/scripts/zsh-path-block.sh"
source "$SCRIPT_DIR/scripts/herdr-usage-common.sh"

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

info() { printf '  %-18s %-28s [%s]\n' "$1" "$2" "$3"; }

# 1) Installer process: PATH as scripts/common.sh set it for these scripts.
#    Shows the tools are installed; says nothing about the user's terminal.
print -- ""
print -- "Executables (installer process PATH, set by scripts/common.sh)"
for executable in $ZPB_TOOLS; do
  executable_path="$(command -v "$executable" 2>/dev/null || print -- 'not found')"
  [[ "$executable_path" == "not found" ]] && result="MISSING" || result="OK"
  report "$executable" "${executable_path/#$HOME/~}" "$result"
done

# 2) A new interactive login zsh started with a clean environment, i.e. what a
#    new terminal window gets from ~/.zshrc. Nothing is inherited from (1).
print -- ""
print -- "New zsh (zsh -l -i, clean environment; what a new terminal gets)"
zpb_plan "$HOME/.zshrc"
if [[ "$ZPB_STATE" == ok ]]; then
  report "~/.zshrc block" "complete" "OK"
elif [[ "$ZPB_STATE" == outdated ]]; then
  # Works in a new shell; only `source ~/.zshrc` adds duplicates. ./setup.sh updates it.
  info "~/.zshrc block" "outdated (run ./setup.sh to update)" "WARN"
else
  report "~/.zshrc block" "$ZPB_STATE: ${ZPB_NOTES[1]} (run ./setup.sh)" "FAIL"
fi
typeset -A fresh_tool_path fresh_tool_rc fresh_tool_version
fresh_path=""
fresh_output="$(zpb_fresh_probe)"
while IFS='|' read -r kind name tool_path tool_rc tool_version; do
  case "$kind" in
    PATH) fresh_path="$name" ;;
    TOOL) fresh_tool_path[$name]="$tool_path"; fresh_tool_rc[$name]="$tool_rc"; fresh_tool_version[$name]="$tool_version" ;;
  esac
done <<< "$fresh_output"
if [[ -z "$fresh_path" ]]; then
  report "new zsh" "did not start or timed out" "FAIL"
else
  for dir in "$HOME/.volta/bin" "$HOME/.local/bin"; do
    count="$(zpb_count_entry "$fresh_path" "$dir")"
    if (( count == 0 )); then
      report "PATH entry" "${dir/#$HOME/~} missing" "MISSING"
    elif (( count == 1 )); then
      report "PATH entry" "${dir/#$HOME/~}" "OK"
    else
      info "PATH entry" "${dir/#$HOME/~} appears $count times" "WARN"
    fi
  done
  for tool in $ZPB_TOOLS; do
    expected="$HOME/$ZPB_TOOL_DIR[$tool]/$tool"
    if [[ -n "$fresh_tool_path[$tool]" ]] && zpb_tool_ok "$fresh_tool_rc[$tool]" "$fresh_tool_version[$tool]"; then
      report "$tool" "${fresh_tool_path[$tool]/#$HOME/~}  $fresh_tool_version[$tool]" "OK"
    elif [[ -n "$fresh_tool_path[$tool]" && "$fresh_tool_rc[$tool]" != 0 ]]; then
      report "$tool" "${fresh_tool_path[$tool]/#$HOME/~} '--version' exited $fresh_tool_rc[$tool]" "FAIL"
    elif [[ -n "$fresh_tool_path[$tool]" ]]; then
      report "$tool" "${fresh_tool_path[$tool]/#$HOME/~} '--version' printed nothing" "FAIL"
    elif [[ -x "$expected" ]]; then
      report "$tool" "installed at ${expected/#$HOME/~} but not on a new zsh PATH" "MISSING"
    else
      report "$tool" "not found in a new zsh" "MISSING"
    fi
  done
fi

# 3) The terminal that started this script. A script cannot change its parent
#    shell's PATH; this is reported only, with what to run there.
print -- ""
print -- "Current terminal (reported only; a script cannot change it)"
caller_missing=0
for dir in "$HOME/.volta/bin" "$HOME/.local/bin"; do
  case ":${CODYSSEY_CALLER_PATH:-}:" in
    *":$dir:"*) info "PATH entry" "${dir/#$HOME/~}" "INFO" ;;
    *) info "PATH entry" "${dir/#$HOME/~} not loaded yet" "ACTION"; caller_missing=1 ;;
  esac
done
if (( caller_missing )); then
  print -- "  -> in this terminal run: source ~/.zshrc   then: herdr --version"
fi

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
# Resolved in a new zsh (see above), not in this process.
herdr_path="${fresh_tool_path[herdr]:-not found in a new zsh}"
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

# Herdr Agent Usage: read-only. No setup action, no new pane, no config write;
# herdr is not even called when no plugin was ever installed.
print -- ""
print -- "Herdr Agent Usage (plugin $HAU_ID)"
if [[ -n "${CODYSSEY_SKIP_HERDR_USAGE:-}" ]]; then
  info "Agent Usage" "skipped (CODYSSEY_SKIP_HERDR_USAGE)" "SKIP"
elif ! hau_have_herdr; then
  report "Agent Usage" "Herdr CLI not installed" "MISSING"
else
  hau_plugin_read
  hau_plugin_state
  plugin_detail="$REPLY"
  case "$HAU_STATE" in
    none)      report "Plugin" "not installed (./scripts/install-herdr-agent-usage.sh)" "MISSING" ;;
    ok)        report "Plugin" "$plugin_detail" "OK" ;;
    other-ref) info "Plugin" "$plugin_detail; expected $HAU_REF" "WARN" ;;
    local|foreign) info "Plugin" "$plugin_detail (not managed by setup)" "WARN" ;;
    disabled)  report "Plugin" "$plugin_detail (herdr plugin enable $HAU_ID)" "DISABLED" ;;
    broken)    report "Plugin" "github:$HAU_REPO@${HAU_P[ref]}" "OK" ;;
  esac
  if [[ "$HAU_STATE" != none ]]; then
    [[ "${HAU_P[enabled]}" == true ]] && report "Enabled" "yes" "OK" || report "Enabled" "no (herdr plugin enable $HAU_ID)" "DISABLED"
    if hau_plugin_binary; then report "Binary" "$REPLY" "OK"; else report "Binary" "$REPLY" "FAIL"; fi
    # Initialized = the plugin config the setup action seeds. Without a server
    # the setup cannot have run yet: MANUAL, not an install failure. A setup
    # that ran and failed is reported as FAIL.
    if [[ -f "$HAU_PLUGIN_CONFIG" ]]; then
      report "Setup" "${HAU_PLUGIN_CONFIG/#$HOME/~}" "OK"
    elif ! hau_server_allowed || ! hau_server_running; then
      info "Setup" "pending: start herdr, then herdr plugin action invoke usagebar.setup" "MANUAL"
    else
      setup_status="$(hau_last_setup_status)"
      case "$setup_status" in
        "")      info "Setup" "not run yet: herdr plugin action invoke usagebar.setup" "MANUAL" ;;
        running) info "Setup" "usagebar.setup still running" "MANUAL" ;;
        # It ran (successfully or not) and left no plugin config: a real error.
        *)       report "Setup" "usagebar.setup $setup_status but no ${HAU_PLUGIN_CONFIG/#$HOME/~} (herdr plugin log list --plugin $HAU_ID)" "FAIL" ;;
      esac
    fi
  fi
  hau_plan "$TT_HERDR_CONFIG"
  case "$HAU_SIDEBAR" in
    ok) report "Sidebar" "\$limit + \$context in [ui.sidebar.agents]" "OK" ;;
    unsupported) info "Sidebar" "custom layout not checked: ${${(M)HAU_NOTES:#sidebar:*}[1]#sidebar: }" "WARN" ;;
    *) report "Sidebar" "\$limit/\$context not shown (./scripts/install-herdr-agent-usage.sh)" "MISSING" ;;
  esac
  for k in $HAU_KEYS; do
    cmd="${${k#*|}%%|*}"
    case "${HAU_KEY[$cmd]}" in
      ok)         report "Key ${k%%|*}" "$cmd" "OK" ;;
      custom:*)   info "Key $cmd" "bound to ${HAU_KEY[$cmd]#custom:}" "OK" ;;
      conflict:*) info "Key ${k%%|*}" "used by ${HAU_KEY[$cmd]#conflict:}; $cmd unbound" "WARN" ;;
      *)          report "Key ${k%%|*}" "$cmd not bound" "MISSING" ;;
    esac
  done
  if [[ ! -f "$TT_HERDR_CONFIG" ]]; then
    report "Config check" "${TT_HERDR_CONFIG/#$HOME/~} missing" "MISSING"
  elif tt_herdr_config_ok "$TT_HERDR_CONFIG"; then
    report "Config check" "herdr config check: ok" "OK"
  else
    report "Config check" "$(hau_line 2 "$REPLY")" "FAIL"
  fi
  # Install checks above; actual numbers depend on the agents' sign-in and data.
  info "Usage numbers" "after a signed-in Claude/Codex turn (not an install check)" "INFO"
fi

print -- ""
print -- "Terminal Design ($THEME_LABEL)"
if [[ -n "${CODYSSEY_SKIP_TERMINAL_THEME:-}" ]]; then
  printf '  %-18s %-28s [%s]\n' "design" "skipped (CODYSSEY_SKIP_TERMINAL_THEME)" "SKIP"
else
  if [[ -n "$TT_THEME_ERROR" ]]; then
    report "Design" "$TT_THEME_ERROR" "FAIL"
  fi
  info "Design" "$TT_THEME ($TT_THEME_SOURCE)" "INFO"
  for entry in "D2Coding:$D2CODING_REGULAR:$D2CODING_REGULAR_SHA256" "D2Coding Bold:$D2CODING_BOLD:$D2CODING_BOLD_SHA256"; do
    font_state="$(tt_font_state "${${entry#*:}%%:*}" "${entry##*:}")"
    [[ "$font_state" == OK ]] && report "${entry%%:*}" "$D2CODING_VERSION, SHA-256 verified" "OK" ||
      report "${entry%%:*}" "${(L)font_state}: ~/Library/Fonts/${${entry#*:}%%:*}" "$font_state"
  done
  terminal_plist="$(mktemp "${TMPDIR:-/tmp}/codyssey-verify.XXXXXX")"
  tt_terminal_export > "$terminal_plist"
  if tt_profile_exists "$terminal_plist" "$TERMINAL_PROFILE_NAME"; then
    report "Terminal profile" "$TERMINAL_PROFILE_NAME" "OK"
    profile_font="$(tt_profile_font "$terminal_plist" "$TERMINAL_PROFILE_NAME")"
    [[ "$profile_font" == "$TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE" ]] && result="OK" || result="MISMATCH"
    report "Profile font" "${profile_font:-unknown}" "$result"
    for kv in $TERMINAL_COLORS; do
      color="$(tt_profile_color "$terminal_plist" "$TERMINAL_PROFILE_NAME" "${kv%%=*}")"
      [[ "$color" == "${kv#*=}" ]] && result="OK" || result="MISMATCH"
      report "${kv%%=*}" "#${color:-?} (expected #${kv#*=})" "$result"
    done
  else
    report "Terminal profile" "$TERMINAL_PROFILE_NAME not found" "MISSING"
  fi
  rm -f "$terminal_plist"
  [[ "$(tt_terminal_default)" == "$TERMINAL_PROFILE_NAME" ]] && result="OK" || result="MISMATCH"
  report "Default profile" "$(tt_terminal_default)" "$result"
  [[ "$(tt_terminal_startup)" == "$TERMINAL_PROFILE_NAME" ]] && result="OK" || result="MISMATCH"
  report "Startup profile" "$(tt_terminal_startup)" "$result"
  # Ghostty: the managed keys, as Ghostty itself resolves them (+show-config
  # reads every config file it uses); without the app, from the config file.
  if [[ -n "${GHOSTTY_CONFIG_FILE:-}" ]]; then
    ghostty_entries=("${(@f)$(tt_ghostty_entries)}")
    if [[ -f "$TT_GHOSTTY_CONFIG" ]]; then
      report "Ghostty config" "${TT_GHOSTTY_CONFIG/#$HOME/~}" "OK"
    else
      report "Ghostty config" "missing: ${TT_GHOSTTY_CONFIG/#$HOME/~}" "MISSING"
    fi
    if ghostty_bin="$(tt_ghostty_bin)"; then
      if "$ghostty_bin" +validate-config >/dev/null 2>&1; then
        report "Ghostty validate" "+validate-config: ok" "OK"
      else
        report "Ghostty validate" "errors: ghostty +validate-config" "FAIL"
      fi
      ghostty_diff="$(tt_ghostty_effective_mismatches)"
    else
      info "Ghostty values" "app not installed: file checked only" "INFO"
      ghostty_diff=""
      for line in $ghostty_entries; do
        id="${line%%|*}"; want="${line##*|}"
        got="$(tt_ghostty_file_value "$TT_GHOSTTY_CONFIG" "$id")"
        [[ "${(L)got}" == "${(L)want}" ]] || ghostty_diff+="$id ${got:-unset} (expected $want)"$'\n'
      done
    fi
    if [[ -z "${ghostty_diff//[[:space:]]/}" ]]; then
      report "Ghostty settings" "${#ghostty_entries}/${#ghostty_entries} as approved" "OK"
    else
      for line in ${(f)ghostty_diff}; do report "Ghostty ${line%% *}" "${line#* }" "MISMATCH"; done
    fi
    auto_update="$(tt_ghostty_file_value "$TT_GHOSTTY_CONFIG" auto-update)"
    if [[ -n "$ghostty_bin" ]]; then
      auto_update="$(tt_ghostty_effective | awk -F'|' '$1 == "auto-update" { print $2; exit }')"
    fi
    [[ "$auto_update" == off ]] && report "Ghostty auto-update" "off" "OK" || report "Ghostty auto-update" "${auto_update:-not off}" "MISMATCH"
  fi
  herdr_value="$(tt_toml_get "$TT_HERDR_CONFIG" theme name)"
  [[ "$herdr_value" == "$HERDR_THEME_NAME" ]] && result="OK" || result="MISMATCH"
  report "Herdr theme" "${herdr_value:-not set}" "$result"
  for kv in $HERDR_THEME_CUSTOM; do
    herdr_value="$(tt_toml_get "$TT_HERDR_CONFIG" theme.custom "${kv%%=*}")"
    [[ "$(tt_upper "$herdr_value")" == "$(tt_upper "${kv#*=}")" ]] && result="OK" || result="MISMATCH"
    report "Herdr ${kv%%=*}" "${herdr_value:-not set}" "$result"
  done
  # Sidebar agent name: colored per agent (Neon) or the plain token (High Contrast).
  agent_state="$(tt_agent_token_state "$TT_HERDR_CONFIG")"
  if [[ -n "$HERDR_AGENT_TOKEN" ]]; then
    case "$agent_state" in
      colored) report "Herdr agent colors" "claude #FF9838, codex #38BDF8" "OK" ;;
      plain)   report "Herdr agent colors" "plain \"agent\" token" "MISMATCH" ;;
      none)    info "Herdr agent colors" "no sidebar rows (Agent Usage step)" "WARN" ;;
      *)       info "Herdr agent colors" "customized token kept" "INFO" ;;
    esac
  else
    case "$agent_state" in
      plain|none) report "Herdr agent name" "plain (no per-agent colors)" "OK" ;;
      *)          info "Herdr agent name" "colored/custom token kept" "INFO" ;;
    esac
  fi
  if [[ -x "$herdr_bin" ]]; then
    tt_herdr_config_ok "$TT_HERDR_CONFIG" && report "Herdr config check" "ok" "OK" || report "Herdr config check" "issues: herdr config check" "FAIL"
  fi
  if [[ -f "$TT_CLAUDE_THEME" ]] && cmp -s "$TT_DATA_DIR/claude-theme-$CLAUDE_THEME_SLUG.json" "$TT_CLAUDE_THEME"; then
    report "Claude theme file" "~/.claude/themes/$CLAUDE_THEME_SLUG.json" "OK"
  else
    report "Claude theme file" "missing or different" "MISSING"
  fi
  # Selection: setup sets it unless the user chose another theme (kept, INFO).
  claude_theme="$(tt_claude_selected)"
  if [[ "$claude_theme" == "custom:$CLAUDE_THEME_SLUG" ]]; then
    report "Claude selected" "$claude_theme" "OK"
  elif tt_claude_selection_ours "$claude_theme"; then
    report "Claude selected" "${claude_theme:-none} (expected custom:$CLAUDE_THEME_SLUG)" "MISMATCH"
  else
    info "Claude selected" "$claude_theme (your choice; /theme)" "INFO"
  fi
  if [[ -n "${CODEX_TUI_THEME:-}" ]]; then
    codex_theme="$(tt_codex_theme)"
    if [[ "$codex_theme" == "$CODEX_TUI_THEME" ]]; then
      report "Codex theme" "$codex_theme" "OK"
    elif [[ -z "$codex_theme" ]]; then
      report "Codex theme" "not set (expected $CODEX_TUI_THEME)" "MISSING"
    else
      info "Codex theme" "$codex_theme (your choice)" "INFO"
    fi
  fi
fi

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
for app in ChatGPT Claude Discord Ghostty; do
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
