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

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/terminal-theme-common.sh"

usage() {
  print -- "Usage: ./scripts/setup-terminal-theme.sh [install | restore [backup-dir]]"
  print -- "Set CODYSSEY_SKIP_TERMINAL_THEME=1 to skip this step in bootstrap.sh."
  print -- "Set CODYSSEY_THEME_PARTS to a subset of \"fonts terminal herdr claude\" to run only those parts."
}

backup_dir=""
manual=()
failed=0

ensure_backup() {
  [[ -n "$backup_dir" ]] && return 0
  backup_dir="$TT_BACKUP_ROOT/terminal-theme-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$backup_dir" && chmod 700 "$TT_BACKUP_ROOT" "$backup_dir" || { error "Cannot create $backup_dir"; return 1; }
  tt_terminal_export > "$backup_dir/com.apple.Terminal.plist"
  print -r -- "$(tt_terminal_default)" > "$backup_dir/terminal-default.txt"
  print -r -- "$(tt_terminal_startup)" > "$backup_dir/terminal-startup.txt"
  if [[ -f "$TT_HERDR_CONFIG" ]]; then cp -p "$TT_HERDR_CONFIG" "$backup_dir/herdr-config.toml"; else : > "$backup_dir/herdr-config.absent"; fi
  if [[ -f "$TT_CLAUDE_THEME" ]]; then cp -p "$TT_CLAUDE_THEME" "$backup_dir/claude-theme.json"; else : > "$backup_dir/claude-theme.absent"; fi
  ok "Backup of current settings: $backup_dir"
}
record() { print -r -- "$*" >> "$backup_dir/manifest.txt"; }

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
      cp -p "$TT_FONT_DIR/$file" "$backup_dir/$file" && record "font_replaced $file"
    else
      record "font_installed $file"
    fi
    cp "$src" "$TT_FONT_DIR/$file" && install "$file"
  done
  rm -rf "$work"
  ok "D2Coding installed in $TT_FONT_DIR"
}

# --- 2. Terminal.app profile ---------------------------------------------------
apply_terminal() {
  print -- "\n[2/4] Terminal.app profile $TERMINAL_PROFILE_NAME (D2Coding $TERMINAL_FONT_SIZE pt)"
  local plist changed=0
  plist="$(mktemp "${TMPDIR:-/tmp}/codyssey-terminal.XXXXXX")" || return 1
  tt_terminal_export > "$plist"

  if ! tt_profile_exists "$plist" "$TERMINAL_PROFILE_NAME"; then
    ensure_backup || { rm -f "$plist"; return 1; }
    install "Importing $TERMINAL_PROFILE_NAME (Terminal opens one window for the import)"
    open "$TT_DATA_DIR/$TERMINAL_PROFILE_NAME.terminal" || { error "Terminal could not import the profile."; rm -f "$plist"; return 1; }
    local i
    for i in {1..20}; do
      sleep 0.5
      tt_terminal_export > "$plist"
      tt_profile_exists "$plist" "$TERMINAL_PROFILE_NAME" && break
    done
    if ! tt_profile_exists "$plist" "$TERMINAL_PROFILE_NAME"; then
      error "Profile import was not confirmed. Double-click terminal/$TERMINAL_PROFILE_NAME.terminal in Finder and run again."
      rm -f "$plist"; return 1
    fi
    record "terminal_profile_imported $TERMINAL_PROFILE_NAME"
    # Close only the idle window the import just opened (nothing else uses the new profile yet).
    terminal_osa "repeat with w in (reverse of (get every window))
      if name of current settings of tab 1 of w is \"$TERMINAL_PROFILE_NAME\" and busy of tab 1 of w is false then close w
    end repeat" || manual+=("Close the extra Terminal window opened by the profile import.")
    changed=1
  else
    # Existing profile: change only what differs.
    local font want got kv key
    font="$(tt_profile_font "$plist" "$TERMINAL_PROFILE_NAME")"
    if [[ "$font" != "$TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE" ]]; then
      ensure_backup || { rm -f "$plist"; return 1; }
      if terminal_osa "set font name of settings set \"$TERMINAL_PROFILE_NAME\" to \"$TERMINAL_FONT_NAME\"
        set font size of settings set \"$TERMINAL_PROFILE_NAME\" to $TERMINAL_FONT_SIZE"; then
        record "terminal_font_changed ${font:-unknown}"; install "Profile font: ${font:-unknown} -> $TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE"; changed=1
      else
        manual+=("Terminal > Settings > Profiles > $TERMINAL_PROFILE_NAME > Text: set font to $TERMINAL_FONT_NAME $TERMINAL_FONT_SIZE pt.")
      fi
    fi
    typeset -A osa_prop=(TextColor "normal text color" BoldTextColor "bold text color" BackgroundColor "background color")
    for kv in $TERMINAL_COLORS; do
      key="${kv%%=*}"; want="${kv#*=}"
      got="$(tt_profile_color "$plist" "$TERMINAL_PROFILE_NAME" "$key")"
      [[ "$got" == "$want" ]] && continue
      ensure_backup || { rm -f "$plist"; return 1; }
      if [[ -n "${osa_prop[$key]}" ]] && terminal_osa "set ${osa_prop[$key]} of settings set \"$TERMINAL_PROFILE_NAME\" to $(osa_color "$want")"; then
        record "terminal_color_changed $key ${got:-unknown}"; install "Profile $key: #${got:-?} -> #$want"; changed=1
      else
        # ANSI colors are not scriptable while Terminal runs; re-import instead of editing its preferences file.
        manual+=("Profile $key is #${got:-?} (expected #$want): delete $TERMINAL_PROFILE_NAME in Terminal > Settings > Profiles, then run this script again.")
      fi
    done
  fi

  # Default and startup profile for new windows.
  local current_default current_startup
  current_default="$(tt_terminal_default)"; current_startup="$(tt_terminal_startup)"
  if [[ "$current_default" != "$TERMINAL_PROFILE_NAME" || "$current_startup" != "$TERMINAL_PROFILE_NAME" ]]; then
    ensure_backup || { rm -f "$plist"; return 1; }
    if terminal_osa "set default settings to settings set \"$TERMINAL_PROFILE_NAME\"
      set startup settings to settings set \"$TERMINAL_PROFILE_NAME\""; then
      record "terminal_default_was $current_default"
      record "terminal_startup_was $current_startup"
      install "Default and startup profile: $current_default -> $TERMINAL_PROFILE_NAME"; changed=1
    else
      manual+=("Terminal > Settings > Profiles: select $TERMINAL_PROFILE_NAME and click Default (macOS may also ask to allow Terminal automation).")
    fi
  fi
  rm -f "$plist"
  (( changed )) && ok "Terminal profile ready. Windows already open keep their profile; open a new window." || skip "Terminal profile already matches"
}

# --- 3. Herdr theme --------------------------------------------------------------
toml_set() { # file section key value  — set one string key inside [section], keep everything else
  awk -v sec="$2" -v key="$3" -v line="$3 = \"$4\"" '
    function hdr(l, s) { s = l; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); return s }
    /^[ \t]*\[[^\[]/ { if (cur == sec && !done) { print line; done = 1 } cur = hdr($0); print; next }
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
  [[ -f "$TT_HERDR_CONFIG" ]] || { : > "$TT_HERDR_CONFIG"; record "herdr_config_created"; }
  local next="$TT_HERDR_CONFIG.codyssey-new"
  cp -p "$TT_HERDR_CONFIG" "$next" || return 1
  for entry in $todo; do
    sec="${entry%%:*}"; key="${${entry#*:}%%:*}"; val="${entry#*:*:}"
    toml_set "$next" "$sec" "$key" "$val" > "$next.tmp" && mv "$next.tmp" "$next" || { rm -f "$next" "$next.tmp"; error "Could not update Herdr config."; return 1; }
    install "Herdr [$sec] $key = \"$val\""
  done
  if command -v herdr >/dev/null 2>&1 && ! HERDR_CONFIG_PATH="$next" herdr config check >/dev/null 2>&1; then
    rm -f "$next"
    error "The updated Herdr config did not pass 'herdr config check'; the original was kept."
    return 1
  fi
  mv "$next" "$TT_HERDR_CONFIG" || { error "Could not write $TT_HERDR_CONFIG"; return 1; }
  record "herdr_config_changed"
  if command -v herdr >/dev/null 2>&1 && herdr status server 2>/dev/null | grep -q '^status: running'; then
    herdr server reload-config >/dev/null 2>&1 && ok "Herdr reloaded the config (panes and agents keep running)" ||
      manual+=("Run: herdr server reload-config")
  else
    ok "Herdr config updated (applies when Herdr starts)"
  fi
}

# --- 4. Claude Code user theme ---------------------------------------------------
apply_claude_theme() {
  print -- "\n[4/4] Claude Code user theme \"$CLAUDE_THEME_NAME\" -> ${TT_CLAUDE_THEME/#$HOME/~}"
  local src="$TT_DATA_DIR/claude-theme-$CLAUDE_THEME_SLUG.json"
  if [[ -f "$TT_CLAUDE_THEME" ]] && cmp -s "$src" "$TT_CLAUDE_THEME"; then
    skip "Claude Code theme file already installed"
  else
    ensure_backup || return 1
    [[ -f "$TT_CLAUDE_THEME" ]] && record "claude_theme_replaced" || record "claude_theme_installed"
    mkdir -p "${TT_CLAUDE_THEME:h}" && cp "$src" "$TT_CLAUDE_THEME" || { error "Could not install the Claude Code theme."; return 1; }
    install "Claude Code theme file"
  fi
  # Selecting a theme is a personal choice made inside Claude Code; it is only explained here.
  print -- "      To use it: in Claude Code run /theme and choose \"$CLAUDE_THEME_NAME\""
  print -- "      (a new themes folder is picked up the next time Claude Code starts)."
}

# --- restore -----------------------------------------------------------------------
restore() {
  local dir="${1:-}"
  if [[ -z "$dir" ]]; then
    dir="$(ls -1dt "$TT_BACKUP_ROOT"/terminal-theme-* 2>/dev/null | head -n 1)"
  fi
  [[ -d "$dir" && -f "$dir/com.apple.Terminal.plist" ]] || { error "No backup found${dir:+ at $dir}. Backups are in $TT_BACKUP_ROOT."; return 1; }
  print -- "Restoring from $dir"
  local m="$dir/manifest.txt" line
  [[ -f "$m" ]] || { warn "The backup has no change list; nothing to undo."; return 0; }

  # Herdr
  if grep -q '^herdr_config_changed' "$m"; then
    if [[ -f "$dir/herdr-config.toml" ]]; then
      cp -p "$dir/herdr-config.toml" "$TT_HERDR_CONFIG" && ok "Herdr config restored"
    elif grep -q '^herdr_config_created' "$m"; then
      rm -f "$TT_HERDR_CONFIG" && ok "Herdr config created by the theme step was removed"
    fi
    command -v herdr >/dev/null 2>&1 && herdr status server 2>/dev/null | grep -q '^status: running' &&
      herdr server reload-config >/dev/null 2>&1 && ok "Herdr reloaded the config"
  fi
  # Claude Code theme file
  if grep -q '^claude_theme_replaced' "$m" && [[ -f "$dir/claude-theme.json" ]]; then
    cp -p "$dir/claude-theme.json" "$TT_CLAUDE_THEME" && ok "Claude Code theme file restored"
  elif grep -q '^claude_theme_installed' "$m"; then
    rm -f "$TT_CLAUDE_THEME" && ok "Claude Code theme file removed (choose another theme with /theme if it was selected)"
  fi
  # Terminal default/startup profile (the imported profile itself is kept)
  local was_default was_startup
  was_default="$(sed -n 's/^terminal_default_was //p' "$m" | head -n 1)"
  was_startup="$(sed -n 's/^terminal_startup_was //p' "$m" | head -n 1)"
  if [[ -n "$was_default" || -n "$was_startup" ]]; then
    if terminal_osa "${was_default:+set default settings to settings set \"$was_default\"}
      ${was_startup:+set startup settings to settings set \"$was_startup\"}"; then
      ok "Terminal default/startup profile: ${was_default:-unchanged} / ${was_startup:-unchanged}"
    else
      warn "Set the Terminal default profile back to \"$was_default\" in Terminal > Settings > Profiles."
    fi
  fi
  grep -q '^terminal_\(color\|font\)_changed' "$m" &&
    warn "Profile colors/font were edited; to undo fully, quit Terminal and run: defaults import com.apple.Terminal \"$dir/com.apple.Terminal.plist\""
  grep -q '^terminal_profile_imported' "$m" &&
    print -- "  The $TERMINAL_PROFILE_NAME profile was left in place; delete it in Terminal > Settings > Profiles if unwanted."
  # Fonts
  while IFS= read -r line; do
    case "$line" in
      "font_installed "*) rm -f "$TT_FONT_DIR/${line#font_installed }" && ok "Removed font ${line#font_installed }" ;;
      "font_replaced "*) cp -p "$dir/${line#font_replaced }" "$TT_FONT_DIR/" && ok "Restored font ${line#font_replaced }" ;;
    esac
  done < "$m"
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

if (( ${#manual} )); then
  print -- "\nManual steps:"
  for line in $manual; do print -r -- "  - $line"; done
fi
[[ -n "$backup_dir" ]] && print -- "Restore with: ./scripts/setup-terminal-theme.sh restore \"$backup_dir\""
if (( failed )); then
  error "Terminal design step did not complete; see the messages above."
  exit 1
fi
(( ${#manual} )) && { warn "Terminal design installed with manual steps remaining."; exit 0; }
ok "Terminal design (High Contrast) ready."
exit 0
