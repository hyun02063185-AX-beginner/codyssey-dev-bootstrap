#!/bin/zsh
# Codyssey terminal design — D2Coding font, Terminal.app profile, Ghostty config,
# Herdr theme colors + sidebar agent colors, Claude Code theme, Codex theme.
#
#   ./scripts/setup-terminal-theme.sh            install, or fix only what differs
#   CODYSSEY_TERMINAL_THEME=high-contrast ./scripts/setup-terminal-theme.sh
#                                                 apply the High Contrast design instead
#   ./scripts/setup-terminal-theme.sh restore    undo the latest run that changed something
#   ./scripts/setup-terminal-theme.sh restore <backup-dir>
#
# Designs: terminal/neon-contrast.env (default) and terminal/high-contrast.env.
# Home directory only, never sudo. Existing Terminal profiles, other Herdr and
# Ghostty settings, keybindings, Agent Usage settings, a Claude Code or Codex
# theme the user chose, running Herdr servers and AI sessions are left alone. Before the
# first change of a run, the current settings are copied to
# ~/.codyssey-backups/terminal-theme-<time>/ (local only, never committed;
# it can hold copies of ~/.claude/settings.json and ~/.codex/config.toml).
# A change is made only after its backup and its change-list entry were
# written. Terminal settings are read back after every change. A run with a
# HOME other than the account home (tests) skips Terminal.app and never asks a
# running Herdr server to reload.

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/terminal-theme-common.sh"

usage() {
  print -- "Usage: ./scripts/setup-terminal-theme.sh [install | restore [backup-dir]]"
  print -- "Set CODYSSEY_SKIP_TERMINAL_THEME=1 to skip this step in bootstrap.sh."
  print -- "Set CODYSSEY_TERMINAL_THEME to one of: ${(j:, :)TT_THEMES} (default: $TT_DEFAULT_THEME)."
  print -- "Set CODYSSEY_THEME_PARTS to a subset of \"fonts terminal ghostty herdr claude codex\" to run only those parts."
}

backup_dir=""
manual=()   # required: the setting is NOT applied until the Owner does this
notes=()    # advisory only: everything is applied
failed=0

# Copy one file into the backup (byte-compared), or mark it absent.
backup_file() { # source backup-name
  if [[ -f "$1" ]]; then cp -p "$1" "$2" && cmp -s "$1" "$2"; else : > "${2%.*}.absent"; fi
}
ensure_backup() {
  [[ -n "$backup_dir" ]] && return 0
  local dir="$TT_BACKUP_ROOT/terminal-theme-$(date +%Y%m%d-%H%M%S)"
  [[ -e "$dir" ]] && dir="$dir-$$"
  if mkdir -p "$dir" && chmod 700 "$TT_BACKUP_ROOT" "$dir" &&
     tt_terminal_export > "$dir/com.apple.Terminal.plist" && plutil -lint "$dir/com.apple.Terminal.plist" >/dev/null 2>&1 &&
     print -r -- "$(tt_terminal_default)" > "$dir/terminal-default.txt" &&
     print -r -- "$(tt_terminal_startup)" > "$dir/terminal-startup.txt" &&
     backup_file "$TT_HERDR_CONFIG" "$dir/herdr-config.toml" &&
     backup_file "$TT_CLAUDE_THEME" "$dir/claude-theme.json" &&
     backup_file "$TT_CLAUDE_SETTINGS" "$dir/claude-settings.json" &&
     backup_file "$TT_GHOSTTY_CONFIG" "$dir/ghostty-config.ghostty" &&
     backup_file "$TT_CODEX_CONFIG" "$dir/codex-config.toml" &&
     backup_file "$TT_THEME_STATE" "$dir/terminal-theme.state" &&
     print -r -- "# changes made by setup-terminal-theme.sh (read by restore)" > "$dir/manifest.txt" &&
     print -r -- "theme $TT_THEME" >> "$dir/manifest.txt"; then
    backup_dir="$dir"
    ok "Backup of current settings: $backup_dir"
    return 0
  fi
  rm -rf "$dir"
  error "Could not write a complete backup to $dir; nothing was changed."
  return 1
}
# Write the change-list entry BEFORE the change; if it cannot be written, the change is not made.
record() {
  print -r -- "$*" >> "$backup_dir/manifest.txt" && grep -Fqx -- "$*" "$backup_dir/manifest.txt" && return 0
  error "Could not write to $backup_dir/manifest.txt; the change was not made."
  return 1
}

terminal_osa() { osascript -e "tell application \"Terminal\"" -e "$1" -e "end tell" >/dev/null 2>&1; }
osa_color() { # RRGGBB -> {r, g, b} in 0..65535
  local h="$1"
  print -r -- "{$(( 16#${h[1,2]} * 257 )), $(( 16#${h[3,4]} * 257 )), $(( 16#${h[5,6]} * 257 ))}"
}

# --- 1. D2Coding ---------------------------------------------------------------
install_fonts() {
  print -- "\n[1/6] D2Coding $D2CODING_VERSION (Regular + Bold) -> $TT_FONT_DIR"
  local reg bold
  reg="$(tt_font_state "$D2CODING_REGULAR" "$D2CODING_REGULAR_SHA256")"
  bold="$(tt_font_state "$D2CODING_BOLD" "$D2CODING_BOLD_SHA256")"
  if [[ "$reg" == OK && "$bold" == OK ]]; then
    skip "D2Coding already installed and verified (SHA-256)"
    return 0
  fi
  local cache="$HOME/Library/Caches/codyssey-dev-bootstrap" work
  mkdir -p "$cache" "$TT_FONT_DIR" || return 1
  work="$(mktemp -d "$cache/d2coding.XXXXXX")" || return 1
  if ! curl -fsSL --proto '=https' --retry 2 --max-time 120 -o "$work/d2coding.zip" "$D2CODING_URL"; then
    error "Could not download D2Coding from the official release; nothing was installed."
    rm -rf "$work"; return 1
  fi
  if [[ "$(tt_sha256 "$work/d2coding.zip")" != "$D2CODING_ZIP_SHA256" ]]; then
    error "D2Coding download does not match the pinned SHA-256; nothing was installed."
    rm -rf "$work"; return 1
  fi
  ditto -x -k "$work/d2coding.zip" "$work/x" || { error "Could not unpack D2Coding."; rm -rf "$work"; return 1; }
  local entry file want state src
  for entry in "$D2CODING_REGULAR:$D2CODING_REGULAR_SHA256:$reg" "$D2CODING_BOLD:$D2CODING_BOLD_SHA256:$bold"; do
    file="${entry%%:*}"; want="${${entry#*:}%%:*}"; state="${entry##*:}"
    [[ "$state" == OK ]] && { skip "$file already installed"; continue; }
    src="$work/x/D2Coding/$file"
    [[ "$(tt_sha256 "$src")" == "$want" ]] || { error "$file in the release does not match its pinned SHA-256."; rm -rf "$work"; return 1; }
    ensure_backup || { rm -rf "$work"; return 1; }
    if [[ "$state" == MISMATCH ]]; then
      { cp -p "$TT_FONT_DIR/$file" "$backup_dir/$file" && cmp -s "$TT_FONT_DIR/$file" "$backup_dir/$file" && record "font_replaced $file"; } ||
        { error "Could not back up the existing $file; it was not replaced."; rm -rf "$work"; return 1; }
    else
      record "font_installed $file" || { rm -rf "$work"; return 1; }
    fi
    if ! cp "$src" "$TT_FONT_DIR/$file" || [[ "$(tt_font_state "$file" "$want")" != OK ]]; then
      error "Could not install $file into $TT_FONT_DIR."
      rm -rf "$work"; return 1
    fi
    install "$file (SHA-256 verified after copy)"
  done
  rm -rf "$work"
  ok "D2Coding installed in $TT_FONT_DIR"
}

# --- 2. Terminal.app profile ---------------------------------------------------
# Items of the live profile that differ from high-contrast.env, one per line.
terminal_mismatches() {
  local plist kv got
  plist="$(mktemp "${TMPDIR:-/tmp}/codyssey-terminal.XXXXXX")" || { print -- "preferences unreadable"; return; }
  tt_terminal_export > "$plist"
  if ! tt_profile_exists "$plist" "$TERMINAL_PROFILE_NAME"; then
    print -- "profile $TERMINAL_PROFILE_NAME missing"
  else
    got="$(tt_profile_font "$plist" "$TERMINAL_PROFILE_NAME")"
    [[ "$got" == "$TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE" ]] || print -- "font ${got:-unknown} (expected $TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE)"
    for kv in $TERMINAL_COLORS; do
      got="$(tt_profile_color "$plist" "$TERMINAL_PROFILE_NAME" "${kv%%=*}")"
      [[ "$got" == "${kv#*=}" ]] || print -- "${kv%%=*} #${got:-?} (expected #${kv#*=})"
    done
  fi
  [[ "$(tt_terminal_default)" == "$TERMINAL_PROFILE_NAME" ]] || print -- "default profile $(tt_terminal_default)"
  [[ "$(tt_terminal_startup)" == "$TERMINAL_PROFILE_NAME" ]] || print -- "startup profile $(tt_terminal_startup)"
  rm -f "$plist"
}
# Terminal may write preferences a moment after a change; read back for up to 5 s.
terminal_settled_mismatches() {
  local i out
  for i in {1..10}; do
    out="$(terminal_mismatches)"
    [[ -z "$out" ]] && return 0
    sleep 0.5
  done
  print -r -- "$out"
}

apply_terminal() {
  print -- "\n[2/6] Terminal.app profile $TERMINAL_PROFILE_NAME (D2Coding $TERMINAL_FONT_SIZE pt)"
  if ! tt_real_environment; then
    skip "Terminal.app settings belong to the account; not touched in a test HOME ($HOME)"
    return 0
  fi
  local before after changed=0 line
  before="$(terminal_mismatches)"
  if [[ -z "$before" ]]; then
    skip "Terminal profile already matches (read back from preferences)"
    return 0
  fi

  if [[ "$before" == *"profile $TERMINAL_PROFILE_NAME missing"* ]]; then
    ensure_backup && record "terminal_profile_imported $TERMINAL_PROFILE_NAME" || return 1
    install "Importing $TERMINAL_PROFILE_NAME (Terminal opens one window for the import)"
    open "$TT_DATA_DIR/$TERMINAL_PROFILE_NAME.terminal" || { error "Terminal could not import the profile."; return 1; }
    local i
    for i in {1..20}; do
      sleep 0.5
      [[ "$(terminal_mismatches)" != *"profile $TERMINAL_PROFILE_NAME missing"* ]] && break
    done
    # The import window is never closed automatically: it may already be in use.
    notes+=("Terminal opened a window for the profile import; close it yourself if you do not need it.")
    changed=1
  else
    # Existing profile: change only what differs.
    local plist kv key want got font
    typeset -A osa_prop=(TextColor "normal text color" BoldTextColor "bold text color" BackgroundColor "background color")
    plist="$(mktemp "${TMPDIR:-/tmp}/codyssey-terminal.XXXXXX")" || return 1
    tt_terminal_export > "$plist"
    font="$(tt_profile_font "$plist" "$TERMINAL_PROFILE_NAME")"
    if [[ "$font" != "$TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE" ]]; then
      ensure_backup && record "terminal_font_changed ${font:-unknown}" || { rm -f "$plist"; return 1; }
      terminal_osa "set font name of settings set \"$TERMINAL_PROFILE_NAME\" to \"$TERMINAL_FONT_NAME\"
        set font size of settings set \"$TERMINAL_PROFILE_NAME\" to $TERMINAL_FONT_SIZE" && changed=1
    fi
    for kv in $TERMINAL_COLORS; do
      key="${kv%%=*}"; want="${kv#*=}"
      got="$(tt_profile_color "$plist" "$TERMINAL_PROFILE_NAME" "$key")"
      [[ "$got" == "$want" || -z "${osa_prop[$key]}" ]] && continue   # ANSI colors: reported below
      ensure_backup && record "terminal_color_changed $key ${got:-unknown}" || { rm -f "$plist"; return 1; }
      terminal_osa "set ${osa_prop[$key]} of settings set \"$TERMINAL_PROFILE_NAME\" to $(osa_color "$want")" && changed=1
    done
    rm -f "$plist"
  fi

  # Default and startup profile for new windows.
  local current_default current_startup
  current_default="$(tt_terminal_default)"; current_startup="$(tt_terminal_startup)"
  if [[ "$current_default" != "$TERMINAL_PROFILE_NAME" || "$current_startup" != "$TERMINAL_PROFILE_NAME" ]]; then
    ensure_backup && record "terminal_default_was $current_default" && record "terminal_startup_was $current_startup" || return 1
    terminal_osa "set default settings to settings set \"$TERMINAL_PROFILE_NAME\"
      set startup settings to settings set \"$TERMINAL_PROFILE_NAME\"" && changed=1
  fi

  # Read back: only what the preferences really show counts as applied.
  after="$(terminal_settled_mismatches)"
  if [[ -z "$after" ]]; then
    ok "Terminal profile applied and read back. Windows already open keep their profile; open a new window."
    return 0
  fi
  for line in ${(f)after}; do
    case "$line" in
      "profile "*) manual+=("Terminal profile was not imported: double-click terminal/$TERMINAL_PROFILE_NAME.terminal in Finder, then run this script again.") ;;
      "default profile"*|"startup profile"*) manual+=("Terminal > Settings > Profiles: select $TERMINAL_PROFILE_NAME and click Default (now: ${line#* profile }; macOS may ask to allow Terminal automation).") ;;
      font*) manual+=("Terminal > Settings > Profiles > $TERMINAL_PROFILE_NAME > Text: set the font to $TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE pt (now: ${line#font }).") ;;
      *) manual+=("Profile color $line: delete $TERMINAL_PROFILE_NAME in Terminal > Settings > Profiles, then run this script again.") ;;
    esac
  done
  print -- "[MANUAL REQUIRED] Terminal profile not fully applied (read back: ${#${(f)after}} item(s) differ)"
  return 0
}

# --- 3. Ghostty config --------------------------------------------------------------
# Only the keys of terminal/$GHOSTTY_CONFIG_FILE are managed. A new config is a
# copy of that file; in an existing one, the lines setting a managed key to
# another value are replaced and every other line (keybindings, fonts the user
# added, comments) is kept. The running Ghostty is never signalled: its windows
# pick the change up on reload (Cmd+Shift+,) or the next start.
apply_ghostty() {
  print -- "\n[3/6] Ghostty config ($THEME_LABEL) -> ${TT_GHOSTTY_CONFIG/#$HOME/~}"
  if [[ -z "${GHOSTTY_CONFIG_FILE:-}" ]]; then
    skip "This design has no Ghostty settings"
    return 0
  fi
  local src="$TT_DATA_DIR/$GHOSTTY_CONFIG_FILE" bin="" line id key val got next
  local -a entries todo
  entries=("${(@f)$(tt_ghostty_entries)}")
  bin="$(tt_ghostty_bin)"
  if [[ ! -f "$TT_GHOSTTY_CONFIG" ]]; then
    ensure_backup && record "ghostty_config_created" || return 1
    mkdir -p "${TT_GHOSTTY_CONFIG:h}" && cp "$src" "$TT_GHOSTTY_CONFIG" && cmp -s "$src" "$TT_GHOSTTY_CONFIG" ||
      { rm -f "$TT_GHOSTTY_CONFIG"; error "Could not write $TT_GHOSTTY_CONFIG"; return 1; }
    install "Ghostty config created (${#entries} managed settings)"
  else
    for line in $entries; do
      id="${line%%|*}"; val="${line##*|}"
      got="$(tt_ghostty_file_value "$TT_GHOSTTY_CONFIG" "$id")"
      [[ "${(L)got}" == "${(L)val}" ]] || todo+=("$line")
    done
    if (( ${#todo} == 0 )); then
      skip "Ghostty config already has the $THEME_LABEL settings"
    else
      ensure_backup || return 1
      next="$TT_GHOSTTY_CONFIG.codyssey-new"
      local ids="${(j: :)${(@)todo%%|*}}"
      # Drop the active (uncommented) lines of the keys that change, then append
      # the approved values once under one comment line.
      awk -v ids=" $ids " '
        /^[ \t]*(#|$)/ { print; next }
        { key = $0; sub(/[ \t]*=.*$/, "", key); gsub(/[ \t]/, "", key); id = key
          if (key == "palette") { v = substr($0, index($0, "=") + 1); sub(/^[ \t]+/, "", v); sub(/[ \t]*=.*$/, "", v); id = "palette:" v }
          if (index(ids, " " id " ")) next
          print }' "$TT_GHOSTTY_CONFIG" > "$next" || { rm -f "$next"; return 1; }
      { [[ -z "$(tail -n 1 "$next")" ]] || print -- ""
        print -r -- "# Codyssey $THEME_LABEL (scripts/setup-terminal-theme.sh)"
        for line in $todo; do key="${${line#*|}%%|*}"; print -r -- "$key = ${line##*|}"; done
      } >> "$next" || { rm -f "$next"; return 1; }
      if [[ -n "$bin" ]] && ! "$bin" +validate-config --config-file="$next" >/dev/null 2>&1; then
        rm -f "$next"
        error "The updated Ghostty config did not pass 'ghostty +validate-config'; the original was kept."
        return 1
      fi
      record "ghostty_config_changed" || { rm -f "$next"; return 1; }
      mv "$next" "$TT_GHOSTTY_CONFIG" || { error "Could not write $TT_GHOSTTY_CONFIG"; return 1; }
      for line in $todo; do install "Ghostty ${${line#*|}%%|*} = ${line##*|}"; done
    fi
  fi
  if [[ -z "$bin" ]]; then
    ok "Ghostty config ready (Ghostty.app not installed yet: setup-apps.sh installs it; verify.sh checks the values Ghostty uses)"
    return 0
  fi
  if ! "$bin" +validate-config >/dev/null 2>&1; then
    manual+=("Ghostty reports config errors: run  $bin +validate-config  and fix the lines it names.")
  fi
  local diff
  diff="$(tt_ghostty_effective_mismatches)"
  if [[ -n "$diff" ]]; then
    for line in ${(f)diff}; do
      manual+=("Ghostty uses $line: another Ghostty config file overrides it (see: $bin +show-config).")
    done
    return 0
  fi
  ok "Ghostty uses the $THEME_LABEL settings (read back with +show-config). Open windows: Cmd+Shift+, reloads the config."
}

# Ask a running Herdr server to re-read config.toml — only in a real run (never from a test HOME).
herdr_reload() { # message
  if ! tt_real_environment; then
    ok "$1 (test HOME or custom HERDR_CONFIG_PATH: running Herdr server not contacted)"
  elif command -v herdr >/dev/null 2>&1 && herdr status server 2>/dev/null | grep -q '^status: running'; then
    if herdr server reload-config >/dev/null 2>&1; then
      ok "$1; Herdr reloaded it (panes and agents keep running)"
    else
      notes+=("Run: herdr server reload-config   (or restart Herdr later) to show the new colors")
      ok "$1 (the running server did not confirm the reload)"
    fi
  else
    ok "$1 (applies when Herdr starts)"
  fi
}

# --- 4. Herdr theme --------------------------------------------------------------
toml_set() { # file section key value  — set one string key inside [section], keep everything else
  awk -v sec="$2" -v key="$3" -v line="$3 = \"$4\"" '
    function hdr(l, s) { s = l; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); return s }
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_.-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { if (cur == sec && !done) { print line; done = 1 } cur = hdr($0); print; next }
    cur == sec && !done && $0 ~ "^[ \t]*" key "[ \t]*=" { print line; done = 1; next }
    { print }
    END { if (!done) { if (cur == sec) print line; else { print ""; print "[" sec "]"; print line } } }' "$1"
}
toml_del() { # file section key  — remove one key line inside [section]
  awk -v sec="$2" -v key="$3" '
    function hdr(l, s) { s = l; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); return s }
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_.-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { cur = hdr($0); print; next }
    cur == sec && $0 ~ "^[ \t]*" key "[ \t]*=" { next }
    { print }' "$1"
}

# Keys another design sets in [theme.custom] that this one does not: removed,
# but only while they still hold that design's value (own values are kept).
herdr_foreign_keys() {
  local other kv key mine=" ${(j: :)${(@)HERDR_THEME_CUSTOM%%=*}} "
  for other in $TT_THEMES; do
    [[ "$other" == "$TT_THEME" ]] && continue
    for kv in ${(f)"$(tt_theme_custom_of "$other")"}; do
      key="${kv%%=*}"
      [[ "$mine" == *" $key "* ]] && continue
      [[ "$(tt_upper "$(tt_toml_get "$TT_HERDR_CONFIG" theme.custom "$key")")" == "$(tt_upper "${kv#*=}")" ]] && print -r -- "$key"
    done
  done
}

# Sets ROWS_NEW to the rows text with the sidebar agent token of this design,
# or to nothing when no change is needed or possible. REPLY: what happened.
herdr_agent_rows() {
  local state text other_token other
  ROWS_NEW=""; REPLY=""
  state="$(tt_agent_token_state "$TT_HERDR_CONFIG")"
  tt_sidebar_rows "$TT_HERDR_CONFIG"; text="$TT_ROWS_TEXT"
  if [[ -n "$HERDR_AGENT_TOKEN" ]]; then
    case "$state" in
      colored) return 0 ;;
      none)  notes+=("Sidebar agent colors need [ui.sidebar.agents] rows (added by the Herdr Agent Usage step); run ./scripts/install-herdr-agent-usage.sh, then this script."); return 0 ;;
      other) notes+=("Sidebar agent token was customized; per-agent colors were not added (kept as it is)."); return 0 ;;
    esac
    while [[ "$text" =~ $TT_PLAIN_AGENT_RE ]]; do
      text="${text[1,MBEGIN-1]}${match[1]}${HERDR_AGENT_TOKEN}${match[2]}${text[MEND+1,-1]}"
    done
    REPLY="sidebar agent name colored per agent"
  else
    # A design without per-agent colors: turn another design's token back into "agent".
    [[ "$state" == none ]] && return 0
    for other in $TT_THEMES; do
      other_token="$(tt_theme_agent_token_of "$other")"
      [[ -n "$other_token" && "$text" == *"$other_token"* ]] || continue
      text="${text//$other_token/\"agent\"}"
      REPLY="sidebar agent name back to the plain token"
    done
    [[ -n "$REPLY" ]] || return 0
  fi
  ROWS_NEW="$text"
}

apply_herdr() {
  print -- "\n[4/6] Herdr theme ($HERDR_THEME_NAME + $THEME_LABEL colors) in ${TT_HERDR_CONFIG/#$HOME/~}"
  local -a wanted=("theme:name:$HERDR_THEME_NAME")
  local kv
  for kv in $HERDR_THEME_CUSTOM; do wanted+=("theme.custom:${kv%%=*}:${kv#*=}"); done
  local entry sec key val todo=() drop=() rows="" rows_note=""
  for entry in $wanted; do
    sec="${entry%%:*}"; key="${${entry#*:}%%:*}"; val="${entry#*:*:}"
    [[ "$(tt_upper "$(tt_toml_get "$TT_HERDR_CONFIG" "$sec" "$key")")" == "$(tt_upper "$val")" ]] || todo+=("$entry")
  done
  drop=(${(f)"$(herdr_foreign_keys)"})
  herdr_agent_rows; rows="$ROWS_NEW"; rows_note="$REPLY"
  if (( ${#todo} == 0 && ${#drop} == 0 )) && [[ -z "$rows" ]]; then
    skip "Herdr theme colors already set"
    return 0
  fi
  ensure_backup || return 1
  mkdir -p "${TT_HERDR_CONFIG:h}" || return 1
  if [[ ! -f "$TT_HERDR_CONFIG" ]]; then
    record "herdr_config_created" && : > "$TT_HERDR_CONFIG" || { error "Could not create $TT_HERDR_CONFIG"; return 1; }
  fi
  local next="$TT_HERDR_CONFIG.codyssey-new"
  cp -p "$TT_HERDR_CONFIG" "$next" || return 1
  if [[ -n "$rows" ]]; then
    # Replace exactly the lines of the rows value (positions from the current file).
    tt_sidebar_rows "$TT_HERDR_CONFIG" || { rm -f "$next"; return 1; }
    local -a L=("${(@f)$(<"$TT_HERDR_CONFIG")}")
    L[TT_ROWS_FROM,TT_ROWS_TO]=("${(@f)rows}")
    print -rl -- "${L[@]}" > "$next" || { rm -f "$next"; return 1; }
    install "Herdr $rows_note"
  fi
  for entry in $todo; do
    sec="${entry%%:*}"; key="${${entry#*:}%%:*}"; val="${entry#*:*:}"
    toml_set "$next" "$sec" "$key" "$val" > "$next.tmp" && mv "$next.tmp" "$next" || { rm -f "$next" "$next.tmp"; error "Could not update Herdr config."; return 1; }
    install "Herdr [$sec] $key = \"$val\""
  done
  for key in $drop; do
    toml_del "$next" theme.custom "$key" > "$next.tmp" && mv "$next.tmp" "$next" || { rm -f "$next" "$next.tmp"; error "Could not update Herdr config."; return 1; }
    install "Herdr [theme.custom] $key removed (set by another Codyssey design)"
  done
  if command -v herdr >/dev/null 2>&1 && ! tt_herdr_config_ok "$next"; then
    rm -f "$next"
    error "The updated Herdr config did not pass 'herdr config check'; the original was kept."
    return 1
  fi
  record "herdr_config_changed" || { rm -f "$next"; return 1; }
  mv "$next" "$TT_HERDR_CONFIG" || { error "Could not write $TT_HERDR_CONFIG"; return 1; }
  herdr_reload "Herdr config updated"
}

# --- 5. Claude Code user theme ---------------------------------------------------
# Write JSON key "theme" with node (keeps key order and the other settings).
claude_select() { # value
  local next="$TT_CLAUDE_SETTINGS.codyssey-new"
  command -v node >/dev/null 2>&1 || return 1
  CODYSSEY_IN="$TT_CLAUDE_SETTINGS" CODYSSEY_OUT="$next" CODYSSEY_THEME_VALUE="$1" node -e '
    const fs = require("fs"), p = process.env.CODYSSEY_IN;
    const s = fs.existsSync(p) ? JSON.parse(fs.readFileSync(p, "utf8")) : {};
    if (s === null || typeof s !== "object" || Array.isArray(s)) process.exit(2);
    s.theme = process.env.CODYSSEY_THEME_VALUE;
    fs.writeFileSync(process.env.CODYSSEY_OUT, JSON.stringify(s, null, 2) + "\n");' 2>/dev/null &&
    [[ "$(plutil -extract theme raw -o - "$next" 2>/dev/null)" == "$1" ]] &&
    mv "$next" "$TT_CLAUDE_SETTINGS" || { rm -f "$next"; return 1; }
}
apply_claude_theme() {
  print -- "\n[5/6] Claude Code user theme \"$CLAUDE_THEME_NAME\" -> ${TT_CLAUDE_THEME/#$HOME/~}"
  local src="$TT_DATA_DIR/claude-theme-$CLAUDE_THEME_SLUG.json"
  if [[ -f "$TT_CLAUDE_THEME" ]] && cmp -s "$src" "$TT_CLAUDE_THEME"; then
    skip "Claude Code theme file already installed"
  else
    ensure_backup || return 1
    if [[ -f "$TT_CLAUDE_THEME" ]]; then record "claude_theme_replaced $CLAUDE_THEME_SLUG"; else record "claude_theme_installed $CLAUDE_THEME_SLUG"; fi || return 1
    mkdir -p "${TT_CLAUDE_THEME:h}" && cp "$src" "$TT_CLAUDE_THEME" && cmp -s "$src" "$TT_CLAUDE_THEME" ||
      { error "Could not install the Claude Code theme."; return 1; }
    install "Claude Code theme file"
  fi
  # Selection: set only when nothing or a Codyssey theme is selected; a theme
  # the user picked (light, dark-ansi, ...) is their choice and stays.
  local want="custom:$CLAUDE_THEME_SLUG" current
  current="$(tt_claude_selected)"
  if [[ "$current" == "$want" ]]; then
    skip "Claude Code already uses \"$CLAUDE_THEME_NAME\""
  elif ! tt_claude_selection_ours "$current"; then
    notes+=("Claude Code keeps your theme \"$current\". To switch: in Claude Code run /theme and choose \"$CLAUDE_THEME_NAME\".")
    ok "Claude Code theme file ready; your selected theme \"$current\" was kept"
  elif [[ -f "$TT_CLAUDE_SETTINGS" ]] && ! plutil -convert xml1 -o /dev/null "$TT_CLAUDE_SETTINGS" >/dev/null 2>&1; then
    manual+=("~/.claude/settings.json is not valid JSON, so the theme was not selected: fix it, or run /theme in Claude Code and choose \"$CLAUDE_THEME_NAME\".")
  else
    ensure_backup || return 1
    if [[ -f "$TT_CLAUDE_SETTINGS" ]]; then record "claude_settings_changed"; else record "claude_settings_created"; fi || return 1
    if claude_select "$want"; then
      install "Claude Code theme selected: $want (was: ${current:-none}); new Claude Code sessions use it"
    else
      manual+=("Could not write ~/.claude/settings.json (needs node). In Claude Code run /theme and choose \"$CLAUDE_THEME_NAME\".")
    fi
  fi
}

# --- 6. Codex theme ---------------------------------------------------------------
apply_codex() {
  print -- "\n[6/6] Codex syntax theme -> ${TT_CODEX_CONFIG/#$HOME/~} [tui] theme"
  if [[ -z "${CODEX_TUI_THEME:-}" ]]; then
    skip "This design does not manage the Codex theme"
    return 0
  fi
  local current next="$TT_CODEX_CONFIG.codyssey-new"
  current="$(tt_codex_theme)"
  if [[ "$current" == "$CODEX_TUI_THEME" ]]; then
    skip "Codex already uses \"$CODEX_TUI_THEME\""
    return 0
  fi
  if [[ -n "$current" ]]; then
    notes+=("Codex keeps your theme \"$current\". To switch: set theme = \"$CODEX_TUI_THEME\" under [tui] in ${TT_CODEX_CONFIG/#$HOME/~} and start a new Codex session.")
    ok "Codex theme \"$current\" was chosen by you; kept"
    return 0
  fi
  ensure_backup || return 1
  mkdir -p "${TT_CODEX_CONFIG:h}" || return 1
  if [[ -f "$TT_CODEX_CONFIG" ]]; then record "codex_config_changed"; else record "codex_config_created"; fi || return 1
  if [[ -f "$TT_CODEX_CONFIG" ]]; then
    toml_set "$TT_CODEX_CONFIG" tui theme "$CODEX_TUI_THEME" > "$next" || { rm -f "$next"; return 1; }
    # Only the one line may differ from the original.
    if [[ "$(diff "$TT_CODEX_CONFIG" "$next" | grep -c '^[<>]')" -gt 2 ]] || [[ "$(tt_toml_get "$next" tui theme)" != "$CODEX_TUI_THEME" ]]; then
      rm -f "$next"; error "Could not add the Codex theme safely; ${TT_CODEX_CONFIG/#$HOME/~} was not changed."; return 1
    fi
    mv "$next" "$TT_CODEX_CONFIG" || { rm -f "$next"; return 1; }
  else
    print -rl -- "[tui]" "theme = \"$CODEX_TUI_THEME\"" > "$TT_CODEX_CONFIG" || return 1
  fi
  install "Codex [tui] theme = \"$CODEX_TUI_THEME\" (new Codex sessions use it)"
}

# --- restore -----------------------------------------------------------------------
# restore_file LABEL TARGET BACKUP-NAME TAG: undo "<TAG>_created" (remove) or
# "<TAG>_changed" (copy the backup back, byte-compared).
restore_file() {
  local label="$1" target="$2" saved="$dir/$3" tag="$4"
  if grep -q "^${tag}_created" "$m"; then
    if rm -f "$target" && [[ ! -e "$target" ]]; then ok "$label: file created by the theme step removed"
    else error "Could not remove $target"; rfail=1; fi
  elif grep -q "^${tag}_changed" "$m"; then
    if [[ -f "$saved" ]] && cp -p "$saved" "$target" && cmp -s "$saved" "$target"; then ok "$label restored"
    else error "Could not restore $target from $saved"; rfail=1; fi
  fi
}
restore() {
  local dir="${1:-}" rfail=0 rmanual=()
  if [[ -z "$dir" ]]; then
    dir="$(ls -1dt "$TT_BACKUP_ROOT"/terminal-theme-* 2>/dev/null | head -n 1)"
  fi
  [[ -d "$dir" && -f "$dir/com.apple.Terminal.plist" ]] || { error "No backup found${dir:+ at $dir}. Backups are in $TT_BACKUP_ROOT."; return 1; }
  print -- "Restoring from $dir"
  local m="$dir/manifest.txt" line
  [[ -f "$m" ]] || { error "The backup has no change list (manifest.txt); nothing can be undone safely."; return 1; }

  # Herdr
  if grep -q '^herdr_config_changed' "$m"; then
    if grep -q '^herdr_config_created' "$m"; then
      if rm -f "$TT_HERDR_CONFIG" && [[ ! -e "$TT_HERDR_CONFIG" ]]; then ok "Herdr config created by the theme step was removed"
      else error "Could not remove $TT_HERDR_CONFIG"; rfail=1; fi
    elif [[ -f "$dir/herdr-config.toml" ]] && cp -p "$dir/herdr-config.toml" "$TT_HERDR_CONFIG" && cmp -s "$dir/herdr-config.toml" "$TT_HERDR_CONFIG"; then
      ok "Herdr config restored"
    else
      error "Could not restore $TT_HERDR_CONFIG from $dir/herdr-config.toml"; rfail=1
    fi
    (( rfail )) || herdr_reload "Herdr config is back"
  fi
  # Claude Code theme file (the slug is in the change list; older lists: High Contrast)
  local slug theme_file
  slug="$(sed -n 's/^claude_theme_\(replaced\|installed\) *//p' "$m" | head -n 1)"
  theme_file="$HOME/.claude/themes/${slug:-codyssey-hc}.json"
  if grep -q '^claude_theme_replaced' "$m"; then
    if [[ -f "$dir/claude-theme.json" ]] && cp -p "$dir/claude-theme.json" "$theme_file" && cmp -s "$dir/claude-theme.json" "$theme_file"; then
      ok "Claude Code theme file restored"
    else
      error "Could not restore $theme_file"; rfail=1
    fi
  elif grep -q '^claude_theme_installed' "$m"; then
    if rm -f "$theme_file" && [[ ! -e "$theme_file" ]]; then
      ok "Claude Code theme file ${theme_file:t} removed"
    else
      error "Could not remove $theme_file"; rfail=1
    fi
  fi
  # Files changed or created as a whole: Claude settings, Ghostty, Codex, design record.
  restore_file "Claude Code settings (theme selection)" "$TT_CLAUDE_SETTINGS" claude-settings.json claude_settings
  restore_file "Ghostty config" "$TT_GHOSTTY_CONFIG" ghostty-config.ghostty ghostty_config
  restore_file "Codex config" "$TT_CODEX_CONFIG" codex-config.toml codex_config
  restore_file "Recorded terminal design" "$TT_THEME_STATE" terminal-theme.state theme_state
  # Terminal default/startup profile (the imported profile itself is kept)
  local was_default was_startup
  was_default="$(sed -n 's/^terminal_default_was //p' "$m" | head -n 1)"
  was_startup="$(sed -n 's/^terminal_startup_was //p' "$m" | head -n 1)"
  if [[ -n "$was_default" || -n "$was_startup" ]]; then
    if ! tt_real_environment; then
      rmanual+=("Terminal default/startup profile was not changed back from a test HOME; run restore as the account.")
    else
      terminal_osa "${was_default:+set default settings to settings set \"$was_default\"}
        ${was_startup:+set startup settings to settings set \"$was_startup\"}"
      sleep 1
      if [[ ( -z "$was_default" || "$(tt_terminal_default)" == "$was_default" ) && ( -z "$was_startup" || "$(tt_terminal_startup)" == "$was_startup" ) ]]; then
        ok "Terminal default/startup profile read back: ${was_default:-unchanged} / ${was_startup:-unchanged}"
      else
        rmanual+=("Terminal > Settings > Profiles: select \"$was_default\" and click Default (read back: $(tt_terminal_default)).")
      fi
    fi
  fi
  grep -q '^terminal_\(color\|font\)_changed' "$m" &&
    rmanual+=("Profile colors/font were edited; to undo them, quit Terminal and run: defaults import com.apple.Terminal \"$dir/com.apple.Terminal.plist\"")
  grep -q '^terminal_profile_imported' "$m" &&
    print -- "  The $TERMINAL_PROFILE_NAME profile was left in place; delete it in Terminal > Settings > Profiles if unwanted."
  # Fonts
  local f
  while IFS= read -r line; do
    case "$line" in
      "font_installed "*)
        f="${line#font_installed }"
        if rm -f "$TT_FONT_DIR/$f" && [[ ! -e "$TT_FONT_DIR/$f" ]]; then ok "Removed font $f"; else error "Could not remove $TT_FONT_DIR/$f"; rfail=1; fi ;;
      "font_replaced "*)
        f="${line#font_replaced }"
        if cp -p "$dir/$f" "$TT_FONT_DIR/$f" && cmp -s "$dir/$f" "$TT_FONT_DIR/$f"; then ok "Restored font $f"; else error "Could not restore $TT_FONT_DIR/$f"; rfail=1; fi ;;
    esac
  done < "$m"

  if (( ${#notes} )); then
    print -- "\nNotes:"
    for line in $notes; do print -r -- "  - $line"; done
  fi
  if (( ${#rmanual} )); then
    print -- "\nManual steps (required):"
    for line in $rmanual; do print -r -- "  - $line"; done
  fi
  if (( rfail )); then
    error "Restore did NOT complete; fix the errors above and run restore again."
    return 1
  fi
  if (( ${#rmanual} )); then
    print -- "[MANUAL REQUIRED] Restore finished except the manual steps above."
    return 3
  fi
  ok "Restore finished."
}

# --- main ------------------------------------------------------------------------------
case "${1:-install}" in
  -h|--help) usage; exit 0 ;;
  restore) restore "${2:-}"; exit $? ;;
  install) ;;
  *) error "Unknown argument: $1"; usage >&2; exit 2 ;;
esac

if [[ -n "${CODYSSEY_SKIP_TERMINAL_THEME:-}" ]]; then
  skip "Terminal design step skipped (CODYSSEY_SKIP_TERMINAL_THEME is set)"
  exit 0
fi
if [[ "$(uname -s)" != "Darwin" ]]; then
  skip "Terminal design is macOS-only"
  exit 0
fi

if [[ -n "$TT_THEME_ERROR" ]]; then
  error "CODYSSEY_TERMINAL_THEME: $TT_THEME_ERROR. Nothing was changed."
  exit 2
fi
print -- "Design: $THEME_LABEL ($TT_THEME, $TT_THEME_SOURCE)"

parts=(${=CODYSSEY_THEME_PARTS:-fonts terminal ghostty herdr claude codex})
(( ${parts[(Ie)fonts]} )) && { install_fonts || failed=1; }
(( ${parts[(Ie)terminal]} )) && { apply_terminal || failed=1; }
(( ${parts[(Ie)ghostty]} )) && { apply_ghostty || failed=1; }
(( ${parts[(Ie)herdr]} )) && { apply_herdr || failed=1; }
(( ${parts[(Ie)claude]} )) && { apply_claude_theme || failed=1; }
(( ${parts[(Ie)codex]} )) && { apply_codex || failed=1; }

# Record the design, so verify.sh and later runs check and keep this one.
if (( ! failed )) && [[ "$(cat "$TT_THEME_STATE" 2>/dev/null)" != "$TT_THEME" ]]; then
  if ensure_backup && { [[ -f "$TT_THEME_STATE" ]] && record "theme_state_changed" || record "theme_state_created"; } &&
     mkdir -p "${TT_THEME_STATE:h}" && print -r -- "$TT_THEME" > "$TT_THEME_STATE"; then
    ok "Design recorded: $TT_THEME (${TT_THEME_STATE/#$HOME/~})"
  else
    error "Could not record the design in $TT_THEME_STATE"; failed=1
  fi
fi

if (( ${#notes} )); then
  print -- "\nNotes:"
  for line in $notes; do print -r -- "  - $line"; done
fi
if (( ${#manual} )); then
  print -- "\nManual steps (required — these settings are NOT applied yet):"
  for line in $manual; do print -r -- "  - $line"; done
fi
[[ -n "$backup_dir" ]] && print -- "Restore with: ./scripts/setup-terminal-theme.sh restore \"$backup_dir\""
if (( failed )); then
  error "Terminal design step did not complete; see the messages above."
  exit 1
fi
if (( ${#manual} )); then
  # Not a PASS: setup.sh reports this step as failed until the manual steps are done.
  print -- "[MANUAL REQUIRED] Terminal design is not fully applied; do the steps above, then run ./scripts/setup-terminal-theme.sh again."
  exit 1
fi
ok "Terminal design ($THEME_LABEL) ready."
exit 0
