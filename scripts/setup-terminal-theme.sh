#!/bin/zsh
# Codyssey High Contrast terminal design — D2Coding font, Terminal.app profile,
# Herdr theme colors and the Claude Code user theme.
#
#   ./scripts/setup-terminal-theme.sh            install, or fix only what differs
#   ./scripts/setup-terminal-theme.sh restore    undo the latest run that changed something
#   ./scripts/setup-terminal-theme.sh restore <backup-dir>
#
# Home directory only, never sudo. Existing Terminal profiles, other Herdr
# settings, running Herdr servers and AI sessions are left alone. Before the
# first change of a run, the current settings are copied to
# ~/.codyssey-backups/terminal-theme-<time>/ (local only, never committed).
# A change is made only after its backup and its change-list entry were
# written. Terminal settings are read back after every change. A run with a
# HOME other than the account home (tests) skips Terminal.app and never asks a
# running Herdr server to reload.

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/terminal-theme-common.sh"

usage() {
  print -- "Usage: ./scripts/setup-terminal-theme.sh [install | restore [backup-dir]]"
  print -- "Set CODYSSEY_SKIP_TERMINAL_THEME=1 to skip this step in bootstrap.sh."
  print -- "Set CODYSSEY_THEME_PARTS to a subset of \"fonts terminal herdr claude\" to run only those parts."
}

backup_dir=""
manual=()   # required: the setting is NOT applied until the Owner does this
notes=()    # advisory only: everything is applied
failed=0

ensure_backup() {
  [[ -n "$backup_dir" ]] && return 0
  local dir="$TT_BACKUP_ROOT/terminal-theme-$(date +%Y%m%d-%H%M%S)"
  if mkdir -p "$dir" && chmod 700 "$TT_BACKUP_ROOT" "$dir" &&
     tt_terminal_export > "$dir/com.apple.Terminal.plist" && plutil -lint "$dir/com.apple.Terminal.plist" >/dev/null 2>&1 &&
     print -r -- "$(tt_terminal_default)" > "$dir/terminal-default.txt" &&
     print -r -- "$(tt_terminal_startup)" > "$dir/terminal-startup.txt" &&
     { if [[ -f "$TT_HERDR_CONFIG" ]]; then cp -p "$TT_HERDR_CONFIG" "$dir/herdr-config.toml" && cmp -s "$TT_HERDR_CONFIG" "$dir/herdr-config.toml"; else : > "$dir/herdr-config.absent"; fi } &&
     { if [[ -f "$TT_CLAUDE_THEME" ]]; then cp -p "$TT_CLAUDE_THEME" "$dir/claude-theme.json" && cmp -s "$TT_CLAUDE_THEME" "$dir/claude-theme.json"; else : > "$dir/claude-theme.absent"; fi } &&
     print -r -- "# changes made by setup-terminal-theme.sh (read by restore)" > "$dir/manifest.txt"; then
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
  print -- "\n[1/4] D2Coding $D2CODING_VERSION (Regular + Bold) -> $TT_FONT_DIR"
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
  print -- "\n[2/4] Terminal.app profile $TERMINAL_PROFILE_NAME (D2Coding $TERMINAL_FONT_SIZE pt)"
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

# --- 3. Herdr theme --------------------------------------------------------------
toml_set() { # file section key value  — set one string key inside [section], keep everything else
  awk -v sec="$2" -v key="$3" -v line="$3 = \"$4\"" '
    function hdr(l, s) { s = l; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); return s }
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_.-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { if (cur == sec && !done) { print line; done = 1 } cur = hdr($0); print; next }
    cur == sec && !done && $0 ~ "^[ \t]*" key "[ \t]*=" { print line; done = 1; next }
    { print }
    END { if (!done) { if (cur == sec) print line; else { print ""; print "[" sec "]"; print line } } }' "$1"
}

apply_herdr() {
  print -- "\n[3/4] Herdr theme ($HERDR_THEME_NAME + High Contrast colors) in ${TT_HERDR_CONFIG/#$HOME/~}"
  local -a wanted=("theme:name:$HERDR_THEME_NAME")
  local kv
  for kv in $HERDR_THEME_CUSTOM; do wanted+=("theme.custom:${kv%%=*}:${kv#*=}"); done
  local entry sec key val todo=()
  for entry in $wanted; do
    sec="${entry%%:*}"; key="${${entry#*:}%%:*}"; val="${entry#*:*:}"
    [[ "$(tt_upper "$(tt_toml_get "$TT_HERDR_CONFIG" "$sec" "$key")")" == "$(tt_upper "$val")" ]] || todo+=("$entry")
  done
  if (( ${#todo} == 0 )); then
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
  for entry in $todo; do
    sec="${entry%%:*}"; key="${${entry#*:}%%:*}"; val="${entry#*:*:}"
    toml_set "$next" "$sec" "$key" "$val" > "$next.tmp" && mv "$next.tmp" "$next" || { rm -f "$next" "$next.tmp"; error "Could not update Herdr config."; return 1; }
    install "Herdr [$sec] $key = \"$val\""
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

# --- 4. Claude Code user theme ---------------------------------------------------
apply_claude_theme() {
  print -- "\n[4/4] Claude Code user theme \"$CLAUDE_THEME_NAME\" -> ${TT_CLAUDE_THEME/#$HOME/~}"
  local src="$TT_DATA_DIR/claude-theme-$CLAUDE_THEME_SLUG.json"
  if [[ -f "$TT_CLAUDE_THEME" ]] && cmp -s "$src" "$TT_CLAUDE_THEME"; then
    skip "Claude Code theme file already installed"
  else
    ensure_backup || return 1
    if [[ -f "$TT_CLAUDE_THEME" ]]; then record "claude_theme_replaced"; else record "claude_theme_installed"; fi || return 1
    mkdir -p "${TT_CLAUDE_THEME:h}" && cp "$src" "$TT_CLAUDE_THEME" && cmp -s "$src" "$TT_CLAUDE_THEME" ||
      { error "Could not install the Claude Code theme."; return 1; }
    install "Claude Code theme file"
  fi
  # Selecting a theme is a personal choice made inside Claude Code; it is only explained here.
  print -- "      To use it: in Claude Code run /theme and choose \"$CLAUDE_THEME_NAME\""
  print -- "      (a new themes folder is picked up the next time Claude Code starts)."
}

# --- restore -----------------------------------------------------------------------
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
  # Claude Code theme file
  if grep -q '^claude_theme_replaced' "$m"; then
    if [[ -f "$dir/claude-theme.json" ]] && cp -p "$dir/claude-theme.json" "$TT_CLAUDE_THEME" && cmp -s "$dir/claude-theme.json" "$TT_CLAUDE_THEME"; then
      ok "Claude Code theme file restored"
    else
      error "Could not restore $TT_CLAUDE_THEME"; rfail=1
    fi
  elif grep -q '^claude_theme_installed' "$m"; then
    if rm -f "$TT_CLAUDE_THEME" && [[ ! -e "$TT_CLAUDE_THEME" ]]; then
      ok "Claude Code theme file removed (choose another theme with /theme if it was selected)"
    else
      error "Could not remove $TT_CLAUDE_THEME"; rfail=1
    fi
  fi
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

parts=(${=CODYSSEY_THEME_PARTS:-fonts terminal herdr claude})
(( ${parts[(Ie)fonts]} )) && { install_fonts || failed=1; }
(( ${parts[(Ie)terminal]} )) && { apply_terminal || failed=1; }
(( ${parts[(Ie)herdr]} )) && { apply_herdr || failed=1; }
(( ${parts[(Ie)claude]} )) && { apply_claude_theme || failed=1; }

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
ok "Terminal design (High Contrast) ready."
exit 0
