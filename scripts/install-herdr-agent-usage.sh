#!/bin/zsh
# Herdr Agent Usage (plugin "usagebar", github.com/senna-lang/herdr-agent-usage):
# plugin install, first-run setup, and the sidebar rows + keybindings in the
# Herdr config.toml.
#
#   ./scripts/install-herdr-agent-usage.sh            install, or fix only what is missing
#   ./scripts/install-herdr-agent-usage.sh restore    undo the latest config change of this script
#   ./scripts/install-herdr-agent-usage.sh restore <backup-dir>
#
#   CODYSSEY_SKIP_HERDR_USAGE=1        skip this step (bootstrap.sh / setup.sh)
#   CODYSSEY_HERDR_USAGE_PARTS="..."   subset of "plugin setup config"
#
# Home directory only, never sudo/Homebrew/Go. The plugin is installed from the
# reviewed release ($HERDR_AGENT_USAGE_REF in versions.env); its own install
# hook verifies the release binary against the release SHA256SUMS. An existing
# install is never updated, replaced or re-initialized. A running Herdr server
# is never started, stopped or restarted: it is only asked to run the setup
# action and to reload the config. Toast notifications, Claude Code
# statusLine and other settings are not touched.

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/herdr-usage-common.sh"

if [[ -n "${CODYSSEY_SKIP_HERDR_USAGE:-}" ]]; then
  skip "Herdr Agent Usage skipped (CODYSSEY_SKIP_HERDR_USAGE is set)"
  exit 0
fi

# Test runs (another HOME, or a custom HERDR_CONFIG_PATH) must never reach the
# Herdr server of the session they were started from.
if ! tt_real_environment; then
  unset HERDR_SOCKET_PATH HERDR_ENV HERDR_PANE_ID HERDR_TAB_ID HERDR_WORKSPACE_ID HERDR_BIN_PATH
fi

parts=(${=CODYSSEY_HERDR_USAGE_PARTS:-plugin setup config})
want() { (( ${parts[(Ie)$1]} )); }
failed=0
manual=()
notes=()
trap '' XFSZ

# --- 1. plugin ---------------------------------------------------------------------
plugin_ok=0
step_plugin() {
  print -- "[1/3] Plugin $HAU_ID ($HAU_REPO@$HAU_REF)"
  hau_plugin_read || { error "Could not read 'herdr plugin list --json'."; failed=1; return; }
  hau_plugin_state
  case "$HAU_STATE" in
    ok) skip "Agent Usage already installed: $REPLY"; plugin_ok=1; return ;;
    other-ref)
      warn "Agent Usage is installed from another ref: $REPLY. Not changed (setup never updates plugins)."
      notes+=("To move to $HAU_REF yourself: herdr plugin update $HAU_ID --yes  (or reinstall with --ref $HAU_REF)")
      plugin_ok=1; return ;;
    local|foreign)
      warn "Plugin id '$HAU_ID' is taken by $REPLY. Not changed."
      manual+=("Plugin '$HAU_ID' comes from $REPLY. To use $HAU_REPO instead, remove it yourself (herdr plugin unlink $HAU_ID, or herdr plugin uninstall <source>) and run this script again.")
      return ;;
    disabled)
      warn "Agent Usage is installed but disabled. Not changed."
      manual+=("Enable it if you want it: herdr plugin enable $HAU_ID")
      return ;;
    broken)
      error "Agent Usage is installed but its binary is unusable ($REPLY)."
      manual+=("Reinstall: herdr plugin uninstall $HAU_ID && ./scripts/install-herdr-agent-usage.sh")
      failed=1; return ;;
  esac

  local cache="$HOME/Library/Caches/codyssey-dev-bootstrap" log
  mkdir -p "$cache" && log="$(mktemp "$cache/herdr-agent-usage.XXXXXX")" || { error "Cannot create a log file in $cache."; failed=1; return; }
  install "Agent Usage $HAU_REF from github.com/$HAU_REPO (release binary checked against SHA256SUMS by the plugin's install hook)"
  if ! hau_herdr plugin install "$HAU_REPO" --ref "$HAU_REF" --yes </dev/null >"$log" 2>&1; then
    error "herdr plugin install failed; Herdr does not register a plugin whose install hook failed:"
    grep -E 'usagebar:|error|Error|failed' "$log" | tail -n 6 | sed 's/^/       /'
    print -r -- "       full output: ${log/#$HOME/~}"
    failed=1; return
  fi
  hau_plugin_read; hau_plugin_state
  if [[ "$HAU_STATE" == ok ]]; then
    rm -f "$log"
    ok "Agent Usage installed: $REPLY, binary: $(hau_plugin_binary; print -r -- "$REPLY")"
    plugin_ok=1
  else
    error "Agent Usage install finished but the plugin is not usable: $REPLY (output: ${log/#$HOME/~})"
    failed=1
  fi
}

# --- 2. first-run setup (usagebar.setup action) --------------------------------------
# Setup seeds the plugin config. The action runs asynchronously in the Herdr
# server, so success is read from the plugin log AND the created config file.
step_setup() {
  print -- "\n[2/3] Plugin setup (usagebar.setup)"
  if (( ! plugin_ok )); then
    skip "Setup skipped: the plugin is not installed from $HAU_REPO."
    return
  fi
  if [[ -f "$HAU_PLUGIN_CONFIG" ]]; then
    skip "Agent Usage already set up: ${HAU_PLUGIN_CONFIG/#$HOME/~}"
    return
  fi
  if ! hau_server_allowed; then
    print -- "[MANUAL] Test HOME: the running Herdr server is not contacted; setup is left for a real run."
    return
  fi
  if ! hau_server_running; then
    print -- "[MANUAL REQUIRED] No Herdr server is running, so setup cannot run now (the server runs plugin actions)."
    manual+=("Start herdr, then in a Herdr terminal run: herdr plugin action invoke usagebar.setup   (or run ./setup.sh again inside Herdr)")
    return
  fi
  local out log_id="" json n i log_status="" code="" err="" tries
  out="$(hau_herdr plugin action invoke "$HAU_ID.setup" 2>&1)"
  log_id="$(hau_json "$out" result.log.log_id)"
  if [[ -z "$log_id" ]]; then
    error "usagebar.setup could not be started: $(hau_line 1 "$out")"
    failed=1; return
  fi
  for (( tries = 0; tries < 120; tries++ )); do
    json="$(hau_herdr plugin log list --plugin "$HAU_ID" --limit 20 2>/dev/null)"
    n="$(hau_json "$json" result.logs)" || n=0
    for (( i = 0; i < n; i++ )); do
      [[ "$(hau_json "$json" "result.logs.$i.log_id")" == "$log_id" ]] || continue
      log_status="$(hau_json "$json" "result.logs.$i.status")"
      code="$(hau_json "$json" "result.logs.$i.exit_code")"
      err="$(hau_json "$json" "result.logs.$i.stderr")"
      break
    done
    [[ -n "$log_status" && "$log_status" != running ]] && break
    sleep 0.5
  done
  if [[ "$log_status" == succeeded && "$code" == 0 && -f "$HAU_PLUGIN_CONFIG" ]]; then
    ok "Agent Usage set up (plugin log $log_id: succeeded): ${HAU_PLUGIN_CONFIG/#$HOME/~}"
  elif [[ -z "$log_status" || "$log_status" == running ]]; then
    error "usagebar.setup did not finish within 60 s (plugin log $log_id). Check: herdr plugin log list --plugin $HAU_ID --limit 5"
    failed=1
  else
    error "usagebar.setup failed (plugin log $log_id: status=$log_status exit=$code)${err:+: $(hau_line -1 "$err")}"
    [[ -f "$HAU_PLUGIN_CONFIG" ]] || print -r -- "       plugin config was not created: ${HAU_PLUGIN_CONFIG/#$HOME/~}"
    print -r -- "       details: herdr plugin log list --plugin $HAU_ID --limit 5"
    failed=1
  fi
}

# --- 3. Herdr config: sidebar rows and keybindings -----------------------------------
reload_herdr() {
  if ! hau_server_allowed; then
    ok "$1 (test HOME or custom HERDR_CONFIG_PATH: running Herdr server not contacted)"
  elif hau_server_running; then
    if hau_herdr server reload-config >/dev/null 2>&1; then
      ok "$1; Herdr reloaded it (panes and agents keep running)"
    else
      ok "$1 (the running server did not confirm the reload)"
      notes+=("Run inside Herdr: herdr server reload-config")
    fi
  else
    ok "$1 (applies when Herdr starts)"
  fi
}

step_config() {
  local cfg="$TT_HERDR_CONFIG" k cmd
  print -- "\n[3/3] Sidebar usage rows and keybindings in ${cfg/#$HOME/~}"
  if [[ -e "$cfg" && ! -f "$cfg" ]] || [[ -e "$cfg" && ! -r "$cfg" ]]; then
    error "$cfg is not a readable regular file; not changed."; failed=1; return
  fi
  hau_plan "$cfg"
  for k in $HAU_KEYS; do
    cmd="${${k#*|}%%|*}"
    case "${HAU_KEY[$cmd]}" in
      ok) skip "Keybinding ${k%%|*} -> $cmd already set" ;;
      custom:*) skip "$cmd is already bound to ${HAU_KEY[$cmd]#custom:} (kept)" ;;
      conflict:*)
        warn "${k%%|*} is already used by ${HAU_KEY[$cmd]#conflict:}; $cmd was NOT bound (your binding is kept)"
        manual+=("Bind $cmd yourself to a free key: add a [[keys.command]] block with key = \"<free key>\", type = \"plugin_action\", command = \"$cmd\" to ${cfg/#$HOME/~}, then: herdr config check && herdr server reload-config") ;;
      add) install "Keybinding ${k%%|*} -> $cmd" ;;
    esac
  done
  case "$HAU_SIDEBAR" in
    ok) skip "Sidebar already shows \$limit and \$context" ;;
    change) for k in $HAU_NOTES; do [[ "$k" == sidebar:* ]] && install "${k#sidebar: }"; done ;;
    unsupported)
      warn "${${(M)HAU_NOTES:#sidebar:*}[1]#sidebar: }"
      manual+=("Sidebar: add \"\$limit\" to the row with \"agent\" and a [\"\$context\"] row in [ui.sidebar.agents] of ${cfg/#$HOME/~} yourself") ;;
  esac
  if ! hau_plan_changes; then
    return 0
  fi

  # An existing config must be valid first: never build on a broken file.
  if [[ -f "$cfg" ]] && ! hau_config_ok "$cfg"; then
    error "The current Herdr config has problems ('herdr config check'); nothing was changed:"
    print -rl -- "${(@f)REPLY}" | head -n 6 | sed 's/^/       /'
    manual+=("Fix ${cfg/#$HOME/~} (herdr config check), then run this script again.")
    failed=1; return
  fi

  # 1) temporary file next to the config, checked byte for byte and by Herdr.
  mkdir -p "${cfg:h}" || { error "Cannot create ${cfg:h}."; failed=1; return; }
  local expected="${(F)HAU_OUT}" tmp backup_dir
  tmp="$(mktemp "${cfg:h}/.config.toml.codyssey.XXXXXX")" || { error "Cannot create a temporary file in ${cfg:h}; nothing was changed."; failed=1; return; }
  if ! print -rl -- "${HAU_OUT[@]}" > "$tmp" || [[ "$(<"$tmp")" != "$expected" ]]; then
    rm -f "$tmp"; error "Could not write the temporary config $tmp; nothing was changed."; failed=1; return
  fi
  if ! hau_config_ok "$tmp"; then
    rm -f "$tmp"
    error "The updated config did not pass 'herdr config check'; nothing was changed:"
    print -rl -- "${(@f)REPLY}" | head -n 6 | sed 's/^/       /'
    failed=1; return
  fi

  # 2) backup (or a marker that there was no file).
  backup_dir="$HAU_BACKUP_ROOT/herdr-agent-usage-$(date +%Y%m%d-%H%M%S)"
  [[ -e "$backup_dir" ]] && backup_dir="$backup_dir-$$"
  if ! { mkdir -p "$backup_dir" && chmod 700 "$HAU_BACKUP_ROOT" "$backup_dir" &&
         if [[ -f "$cfg" ]]; then cp -p "$cfg" "$backup_dir/config.toml" && cmp -s "$cfg" "$backup_dir/config.toml"; else : > "$backup_dir/config.absent"; fi &&
         print -r -- "${cfg}" > "$backup_dir/path.txt"; }; then
    rm -f "$tmp"; rm -rf "$backup_dir"
    error "Could not write a complete backup to $backup_dir; nothing was changed."; failed=1; return
  fi

  # 3) write in place (keeps a symlinked config and its permissions); on failure restore.
  if ! cat "$tmp" > "$cfg" 2>/dev/null || [[ "$(<"$cfg")" != "$expected" ]]; then
    rm -f "$tmp"
    if [[ -f "$backup_dir/config.toml" ]] && cmp -s "$backup_dir/config.toml" "$cfg"; then
      rm -rf "$backup_dir"; error "Could not write $cfg (permissions?); it was not changed."
    elif [[ -f "$backup_dir/config.toml" ]] && cat "$backup_dir/config.toml" > "$cfg" && cmp -s "$backup_dir/config.toml" "$cfg"; then
      error "Could not write $cfg; the original was restored (copy in $backup_dir)."
    elif [[ -f "$backup_dir/config.absent" ]]; then
      [[ -L "$cfg" ]] || rm -f "$cfg"; rm -rf "$backup_dir"; error "Could not write $cfg."
    else
      error "Could not write $cfg and could not restore it; the original is in $backup_dir/config.toml."
    fi
    failed=1; return
  fi
  rm -f "$tmp"
  print -r -- "       backup: ${backup_dir/#$HOME/~}"
  reload_herdr "Herdr config updated"
}

# --- restore -----------------------------------------------------------------------
restore() {
  local dir="${1:-}" cfg
  [[ -n "$dir" ]] || dir="$(ls -1dt "$HAU_BACKUP_ROOT"/herdr-agent-usage-* 2>/dev/null | head -n 1)"
  [[ -d "$dir" && -f "$dir/path.txt" ]] || { error "No backup found${dir:+ at $dir}. Backups are in $HAU_BACKUP_ROOT."; return 1; }
  cfg="$(<"$dir/path.txt")"
  print -- "Restoring $cfg from $dir"
  if [[ -f "$dir/config.absent" ]]; then
    rm -f "$cfg" && [[ ! -e "$cfg" ]] || { error "Could not remove $cfg"; return 1; }
    ok "Herdr config created by this script was removed"
  elif cat "$dir/config.toml" > "$cfg" && cmp -s "$dir/config.toml" "$cfg"; then
    ok "Herdr config restored"
  else
    error "Could not restore $cfg from $dir/config.toml"; return 1
  fi
  reload_herdr "Herdr config is back"
  print -- "The plugin itself stays installed. To remove it: herdr plugin uninstall $HAU_ID"
}

# --- main --------------------------------------------------------------------------
case "${1:-install}" in
  -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  restore) restore "${2:-}"; exit $? ;;
  install) ;;
  *) error "Unknown argument: $1"; exit 2 ;;
esac

if ! hau_have_herdr; then
  error "Herdr CLI is not installed; run scripts/install-herdr.sh first."
  exit 1
fi
herdr_version="$(hau_herdr_version)"
if ! hau_version_ge "${herdr_version:-0}" "$HAU_MIN_HERDR"; then
  error "Herdr ${herdr_version:-?} is older than $HAU_MIN_HERDR, which Agent Usage needs. Update with: herdr update"
  exit 1
fi

want plugin && step_plugin
if ! want plugin; then hau_plugin_read; hau_plugin_state; [[ "$HAU_STATE" == (ok|other-ref) ]] && plugin_ok=1; fi
want setup && step_setup
want config && step_config

print -- ""
for item in $notes; do print -r -- "  note: $item"; done
for item in $manual; do print -r -- "  [MANUAL] $item"; done
print -- "  Usage numbers appear after a signed-in Claude/Codex session finishes a turn;"
print -- "  empty meters before that are not an install problem."
(( failed )) && exit 1
exit 0
