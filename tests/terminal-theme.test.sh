#!/bin/zsh
# Tests for the Ghostty install (setup-apps.sh), the terminal designs
# (scripts/setup-terminal-theme.sh: Neon Contrast default, High Contrast kept),
# their checks in verify.sh, the Agent Usage sidebar check with colored rows,
# and scripts/herdr-standalone.sh.
#
# Every case runs with `env -i` in its own temporary HOME: the account's
# Ghostty/Herdr/Claude/Codex settings and Terminal.app preferences are never
# written, and the running Herdr server is never contacted. The installed
# Ghostty.app (~/Applications or /Applications) is only read, to validate and
# resolve configs of the temporary HOMEs. Needs network for case 1 (Ghostty DMG).
#
#   ./tests/terminal-theme.test.sh

ROOT="${0:A:h:h}"
REAL_HOME="$HOME"
HERDR_REAL="$HOME/.local/bin/herdr"
source "$ROOT/versions.env"
[[ -x "$HERDR_REAL" ]] || { print -- "Herdr CLI not found at $HERDR_REAL"; exit 1; }
REAL_APPS="$REAL_HOME/Applications"
[[ -x "$REAL_APPS/Ghostty.app/Contents/MacOS/ghostty" ]] || REAL_APPS="/Applications"
HAVE_GHOSTTY=0
[[ -x "$REAL_APPS/Ghostty.app/Contents/MacOS/ghostty" ]] && HAVE_GHOSTTY=1

pass=0 fail=0 skipped=()
check() {
  local label="$1"; shift
  if "$@"; then print -r -- "  PASS  $label"; (( pass++ )); else print -r -- "  FAIL  $label"; (( fail++ )); fi
}
has() { grep -Fq -- "$2" <<< "$1"; }
hasnt() { ! grep -Fq -- "$2" <<< "$1"; }

homes=()
new_home() {
  REPLY="$(mktemp -d /tmp/cdyg.XXXXXX)" || exit 1
  mkdir -p "$REPLY/.local/bin" && ln -s "$HERDR_REAL" "$REPLY/.local/bin/herdr"
  homes+=("$REPLY")
}
cleanup() { local h; for h in $homes; do chmod -R u+w "$h" 2>/dev/null; rm -rf "$h"; done; }
trap cleanup EXIT

# in_home HOME cmd...: clean environment (no HERDR_* from this session). Ghostty
# is looked up in $APPS (default: the installed one, read only).
in_home() {
  local h="$1"; shift
  env -i HOME="$h" USER="${USER:-}" LOGNAME="${LOGNAME:-}" TMPDIR="${TMPDIR:-/tmp}" LANG=en_US.UTF-8 \
    VOLTA_HOME="$REAL_HOME/.volta" PATH="$h/.local/bin:$REAL_HOME/.volta/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    CODYSSEY_USER_APPS_DIR="${APPS:-$REAL_APPS}" CODYSSEY_SYSTEM_APPS_DIR="${SYSAPPS:-/Applications}" \
    CODYSSEY_THEME_PARTS="${PARTS:-ghostty herdr claude codex}" \
    ${THEME:+CODYSSEY_TERMINAL_THEME="$THEME"} \
    "$@"
}
theme() { local h="$1"; shift; in_home "$h" "$ROOT/scripts/setup-terminal-theme.sh" "$@" 2>&1; }
gcfg() { print -r -- "$1/.config/ghostty/config.ghostty"; }
hcfg() { print -r -- "$1/.config/herdr/config.toml"; }
sum() { [[ -f "$1" ]] && shasum -a 256 "$1" | awk '{print $1}' || print absent; }
backups() { print -l -- "$1"/.codyssey-backups/terminal-theme-*(N/) | grep -c . ; }
# Settings only: Codex writes run-time locks under ~/.codex/tmp when verify.sh runs codex --version.
snap() { (cd "$1" && find .config .claude .codex -type f ! -name '*.log' ! -path './.codex/tmp/*' ! -path '.codex/tmp/*' -exec shasum {} + 2>/dev/null | sort); }
config_ok() { [[ "$(in_home "$1" env HERDR_CONFIG_PATH="$(hcfg "$1")" herdr config check 2>&1)" == "config: ok" ]]; }
count() { grep -c -E -- "$2" "$1" 2>/dev/null; }
verify_design() { in_home "$1" "$ROOT/verify.sh" 2>&1 | sed -n '/^Terminal Design/,/^GitHub/p'; }
# A Herdr config as the Agent Usage step leaves it (plain agent token).
usage_config() {
  mkdir -p "${1:h}"
  cat > "$1" <<'EOF'
onboarding = false

[theme]
name = "catppuccin"

[ui.sidebar.agents]
row_gap = 0
rows = [
  ["state_icon", "$title"],
  ["agent", "$limit"],
  ["$context"],
]

[[keys.command]]
key = "ctrl+shift+u"
type = "plugin_action"
command = "usagebar.open-limits"
description = "Agent Usage: open limits pane"

[[keys.command]]
key = "ctrl+shift+m"
type = "plugin_action"
command = "usagebar.refresh"
description = "Agent Usage: refresh sidebar meters"
EOF
}
source "$ROOT/terminal/neon-contrast.env"
NEON_TOKEN="$HERDR_AGENT_TOKEN"; NEON_KEYS=(${HERDR_THEME_CUSTOM%%=*})

# ----------------------------------------------------------------------------------
print -- "1. Ghostty: pinned DMG installed into ~/Applications, then SKIP"
new_home; A="$REPLY"; mkdir -p "$A/Applications" "$A/SysApps" "$A/Downloads"
apps() { APPS="$A/Applications" SYSAPPS="$A/SysApps" in_home "$A" env CODYSSEY_APPS=Ghostty \
  CODYSSEY_DOWNLOADS_DIR="$A/Downloads" CODYSSEY_CACHE_DIR="$A/cache" "$ROOT/setup-apps.sh" 2>&1 </dev/null; }
out="$(apps)"; rc=$?
check "exit 0, INSTALL reported" test $rc -eq 0 -a -n "$(grep -F '[OK] Ghostty installed: 1.4.0' <<< "$out")"
app="$A/Applications/Ghostty.app"
check "bundle id com.mitchellh.ghostty, version $GHOSTTY_VERSION" \
  test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")/$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "com.mitchellh.ghostty/$GHOSTTY_VERSION"
check "signed by Team ID 24VZTF6M5V" test "$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')" = 24VZTF6M5V
check "Gatekeeper accepts it (notarized)" spctl --assess --type execute "$app"
check "runs on this CPU ($(uname -m))" test -n "$(lipo -archs "$app/Contents/MacOS/ghostty" | grep -w "$(uname -m)")"
check "temporary DMG and mount removed" test -z "$(ls "$A/cache" 2>/dev/null)"
inode="$(stat -f %i "$app")"
out="$(apps)"; rc=$?
check "second run: SKIP, app not replaced, no backup bundle" \
  test $rc -eq 0 -a -n "$(grep -F '[SKIP] Ghostty: 1.4.0 already installed' <<< "$out")" -a "$(stat -f %i "$app")" = "$inode" -a -z "$(ls -A "$A/Applications" | grep -v '^Ghostty.app$')"
check "no sudo / Homebrew in the install path" \
  test -z "$(grep -n -E '(^|[^A-Za-z_])(sudo|brew)([^A-Za-z_]|$)' "$ROOT/setup-apps.sh" "$ROOT/scripts/apps-common.sh" | grep -v '^[^:]*:[0-9]*:[[:space:]]*#' | grep -v 'Never uses sudo')"

print -- "2. Ghostty: wrong checksum, wrong host and a foreign app are refused"
new_home; B="$REPLY"
out="$(in_home "$B" zsh -c 'source '"$ROOT"'/scripts/apps-common.sh; APP_DMG_SHA256[Ghostty]=0000; download_app_dmg Ghostty "$HOME/g.dmg"; print -r -- "rc=$? $REPLY"; [[ -e "$HOME/g.dmg" ]] && print left')"
check "checksum mismatch: refused, file removed" test "$out" = "rc=1 downloaded DMG does not match the pinned SHA-256"
out="$(in_home "$B" zsh -c 'source '"$ROOT"'/scripts/apps-common.sh; APP_DOWNLOAD_URL[Ghostty]=https://github.com/; download_app_dmg Ghostty "$HOME/g.dmg"; print -r -- "rc=$? $REPLY"')"
check "download from another host: refused" has "$out" "rc=1 download ended on an unexpected host: github.com"
out="$(in_home "$B" zsh -c 'source '"$ROOT"'/scripts/apps-common.sh; app_check "'"$REAL_APPS"'/Ghostty.app" Claude; print -r -- "rc=$? $REPLY"')"
check "app with another bundle id / team: rejected" has "$out" "rc=1 unexpected bundle id: com.mitchellh.ghostty"

# ----------------------------------------------------------------------------------
print -- "3. Neon Contrast on a fresh HOME (Agent Usage rows already present)"
new_home; N="$REPLY"; usage_config "$(hcfg "$N")"
out="$(theme "$N")"; rc=$?
check "exit 0" test $rc -eq 0
check "Ghostty config = approved file" cmp -s "$ROOT/terminal/ghostty-codyssey.ghostty" "$(gcfg "$N")"
check "Herdr: 15 Neon colors set" test "$(for k in $NEON_KEYS; do grep -c "^$k = " "$(hcfg "$N")"; done | grep -c '^1$')" -eq 15
check "Herdr: agent name colored (claude #FF9838, codex #38BDF8), \$limit kept" \
  test -n "$(grep -F "[$NEON_TOKEN, \"\$limit\"]," "$(hcfg "$N")")"
check "Herdr: Agent Usage keys and \$context kept" test "$(count "$(hcfg "$N")" 'usagebar\.|"\$context"')" -eq 3
check "Herdr config passes herdr config check" config_ok "$N"
check "Claude theme file installed and selected" \
  test "$(sum "$N/.claude/themes/codyssey-neon.json")" = "$(sum "$ROOT/terminal/claude-theme-codyssey-neon.json")" -a "$(plutil -extract theme raw "$N/.claude/settings.json")" = custom:codyssey-neon
check "Codex [tui] theme = dracula" test "$(cat "$N/.codex/config.toml")" = $'[tui]\ntheme = "dracula"'
check "design recorded: neon-contrast" test "$(cat "$N/.config/codyssey-dev-bootstrap/terminal-theme")" = neon-contrast
check "running Herdr server not contacted (test HOME)" has "$out" "running Herdr server not contacted"
if (( HAVE_GHOSTTY )); then
  check "Ghostty resolves every managed value (+show-config)" has "$out" "Ghostty uses the Neon Contrast settings"
else
  skipped+=("Ghostty +show-config read-back (no Ghostty.app installed)")
fi

print -- "4. Repeat run: nothing changes, no duplicates, no new backup"
before="$(snap "$N")"; nb="$(backups "$N")"
out="$(theme "$N")"; rc=$?
check "exit 0, every part SKIP" test $rc -eq 0 -a -z "$(grep -E '^\[(INSTALL|OK\] Backup)' <<< "$out")"
check "files byte-identical" test "$(snap "$N")" = "$before"
check "no new backup" test "$(backups "$N")" -eq "$nb"
check "each managed Ghostty key once" test -z "$(grep -v -E '^[[:space:]]*(#|$)' "$(gcfg "$N")" | sed 's/ = \([0-9]*\)=.*/ \1/; s/ = .*//' | sort | uniq -d)"
check "agent token once, [theme.custom] once" test "$(grep -c -F 'token = "agent"' "$(hcfg "$N")")/$(grep -c '^\[theme.custom\]$' "$(hcfg "$N")")" = 1/1

print -- "5. Agent Usage reads the colored sidebar as OK (no WARN)"
v="$(in_home "$N" env CODYSSEY_SKIP_TERMINAL_THEME=1 "$ROOT/verify.sh" 2>&1 | sed -n '/^Herdr Agent Usage/,/^Terminal Design/p')"
check "verify: Sidebar [OK]" has "$v" 'Sidebar            $limit + $context in [ui.sidebar.agents] [OK]'
check "verify: no sidebar WARN" hasnt "$v" "custom layout not checked"
out="$(in_home "$N" env CODYSSEY_HERDR_USAGE_PARTS=config "$ROOT/scripts/install-herdr-agent-usage.sh" 2>&1)"
check "Agent Usage installer: sidebar already shows, config unchanged" test -n "$(grep -F 'Sidebar already shows' <<< "$out")" -a "$(snap "$N")" = "$before"

print -- "6. verify.sh: Neon Contrast section"
v="$(verify_design "$N")"
check "header and design line" test -n "$(grep -F 'Terminal Design (Neon Contrast)' <<< "$v")" -a -n "$(grep -F 'neon-contrast (last applied)' <<< "$v")"
check "15 Herdr colors OK" test "$(grep -c -E '^  Herdr ('"${(j:|:)NEON_KEYS}"') +#[0-9A-F]{6} +\[OK\]' <<< "$v")" -eq 15
for l in 'Herdr agent colors' 'Ghostty config' 'Ghostty settings' 'Ghostty auto-update' 'Claude theme file' 'Claude selected' 'Codex theme'; do
  check "$l [OK]" test -n "$(grep -E "^  $l .*\[OK\]$" <<< "$v")"
done
(( HAVE_GHOSTTY )) && check "Ghostty validate [OK]" test -n "$(grep -E '^  Ghostty validate .*\[OK\]$' <<< "$v")"
check "no MISMATCH/MISSING/FAIL in Ghostty, Herdr, Claude, Codex lines" \
  test -z "$(grep -E '^  (Ghostty|Herdr|Claude|Codex|Design)' <<< "$v" | grep -E '\[(MISMATCH|MISSING|FAIL|WARN)\]')"

print -- "7. Existing Ghostty config: user lines kept, only differing keys replaced"
new_home; G="$REPLY"; mkdir -p "${$(gcfg "$G"):h}"
print -rl -- '# my settings' 'keybind = super+k=clear_screen' 'font-size = 13' 'palette = 1=#FF0000' 'palette = 7=#777777' 'cursor-style = bar' 'theme = Catppuccin Mocha' > "$(gcfg "$G")"
out="$(PARTS=ghostty theme "$G")"; rc=$?
cfg="$(<"$(gcfg "$G")")"
check "exit 0" test $rc -eq 0
check "user lines kept (comment, keybind, palette 1, cursor-style, theme)" \
  test -n "$(grep -Fx 'keybind = super+k=clear_screen' <<< "$cfg")" -a -n "$(grep -Fx 'palette = 1=#FF0000' <<< "$cfg")" -a -n "$(grep -Fx 'cursor-style = bar' <<< "$cfg")" -a -n "$(grep -Fx '# my settings' <<< "$cfg")" -a "$(grep -c '^theme = ' <<< "$cfg")" -eq 1
check "differing values replaced once (font-size 15, palette 7)" \
  test "$(grep -c '^font-size = ' <<< "$cfg")/$(grep '^font-size = ' <<< "$cfg")/$(grep -c '^palette = 7=' <<< "$cfg")/$(grep '^palette = 7=' <<< "$cfg")" = "1/font-size = 15/1/palette = 7=#BFC5D8"
check "backup holds the original" test -n "$(grep -Fx 'font-size = 13' "$G"/.codyssey-backups/terminal-theme-*/ghostty-config.ghostty)"
(( HAVE_GHOSTTY )) && check "Ghostty resolves the managed values" has "$out" "Ghostty uses the Neon Contrast settings"
before="$(snap "$G")"; out="$(PARTS=ghostty theme "$G")"
check "repeat: unchanged" test "$(snap "$G")" = "$before" -a -n "$(grep -F '[SKIP] Ghostty config already has' <<< "$out")"
out="$(PARTS=ghostty theme "$G" restore)"
check "restore: original Ghostty config back" test "$(sum "$(gcfg "$G")")" = "$(sum "$(print -l -- "$G"/.codyssey-backups/terminal-theme-*/ghostty-config.ghostty(N) | head -n 1)")"

print -- "8. A theme the user chose for Claude Code or Codex is kept"
new_home; U="$REPLY"; mkdir -p "$U/.claude" "$U/.codex"
print -r -- '{"model": "opus", "theme": "light"}' > "$U/.claude/settings.json"
print -rl -- 'model = "gpt-5"' '' '[tui]' 'theme = "github"' > "$U/.codex/config.toml"
cs="$(sum "$U/.claude/settings.json")" xs="$(sum "$U/.codex/config.toml")"
out="$(PARTS="claude codex" theme "$U")"; rc=$?
check "exit 0, both files unchanged" test $rc -eq 0 -a "$(sum "$U/.claude/settings.json")" = "$cs" -a "$(sum "$U/.codex/config.toml")" = "$xs"
check "notes explain how to switch" test -n "$(grep -F 'Claude Code keeps your theme "light"' <<< "$out")" -a -n "$(grep -F 'Codex keeps your theme "github"' <<< "$out")"
v="$(verify_design "$U")"
check "verify: INFO, not a failure" test -n "$(grep -E '^  Claude selected +light .*\[INFO\]' <<< "$v")" -a -n "$(grep -E '^  Codex theme +github .*\[INFO\]' <<< "$v")"
print -r -- '{"model": "opus", "theme": "custom:codyssey-hc"}' > "$U/.claude/settings.json"
print -rl -- 'model = "gpt-5"' '' '[tui]' 'alt_screen = true' > "$U/.codex/config.toml"
out="$(PARTS="claude codex" theme "$U")"
check "a Codyssey theme is switched, other Claude settings kept (key order too)" \
  test "$(tr -d ' \n' < "$U/.claude/settings.json")" = '{"model":"opus","theme":"custom:codyssey-neon"}'
check "Codex: one line added inside [tui], rest unchanged" \
  test "$(cat "$U/.codex/config.toml")" = $'model = "gpt-5"\n\n[tui]\nalt_screen = true\ntheme = "dracula"'

print -- "9. Switch to High Contrast and back (restore)"
neon_snap="$(snap "$N")"
out="$(THEME=high-contrast theme "$N")"; rc=$?
source "$ROOT/terminal/high-contrast.env"
HC_KEYS=(${HERDR_THEME_CUSTOM%%=*})
check "exit 0" test $rc -eq 0
check "High Contrast colors set" test "$(for kv in $HERDR_THEME_CUSTOM; do grep -ci "^${kv%%=*} = \"${kv#*=}\"" "$(hcfg "$N")"; done | grep -c '^1$')" -eq ${#HC_KEYS}
check "Neon-only keys removed (accent, mauve, peach, ...)" test -z "$(grep -E '^(accent|active_row_bg|selection_bg|mauve|green|yellow|red|blue|teal|peach) = ' "$(hcfg "$N")")"
check "agent name back to the plain token, \$limit kept" test -n "$(grep -F '["agent", "$limit"],' "$(hcfg "$N")")" -a -z "$(grep -F 'token = "agent"' "$(hcfg "$N")")"
check "Claude switched to codyssey-hc (a Codyssey selection)" test "$(plutil -extract theme raw "$N/.claude/settings.json")" = custom:codyssey-hc
check "Codex left alone" test "$(cat "$N/.codex/config.toml")" = $'[tui]\ntheme = "dracula"'
check "design recorded: high-contrast; verify follows it" \
  test "$(cat "$N/.config/codyssey-dev-bootstrap/terminal-theme")" = high-contrast -a -n "$(verify_design "$N" | grep -F 'Terminal Design (High Contrast)')"
check "Herdr config passes herdr config check" config_ok "$N"
out="$(theme "$N" restore)"; rc=$?
check "restore: exit 0, Neon files byte-identical again" test $rc -eq 0 -a "$(snap "$N")" = "$neon_snap"

print -- "10. Own [theme.custom] values survive a design switch"
new_home; O="$REPLY"; usage_config "$(hcfg "$O")"
theme "$O" >/dev/null
sed -i '' 's/^accent = .*/accent = "#123456"/' "$(hcfg "$O")"
THEME=high-contrast theme "$O" >/dev/null
check "accent with an own value kept; Neon-valued mauve removed" \
  test -n "$(grep -Fx 'accent = "#123456"' "$(hcfg "$O")")" -a -z "$(grep '^mauve = ' "$(hcfg "$O")")"

print -- "11. Invalid design name: nothing changes"
before="$(snap "$O")"; nb="$(backups "$O")"
out="$(THEME=rainbow theme "$O")"; rc=$?
check "exit 2, files unchanged, no backup" test $rc -eq 2 -a "$(snap "$O")" = "$before" -a "$(backups "$O")" -eq "$nb"
check "message names the choices" has "$out" 'unknown design "rainbow" (choose: neon-contrast, high-contrast)'

print -- "12. Customized agent token: kept, reported"
new_home; C="$REPLY"; usage_config "$(hcfg "$C")"
sed -i '' 's/\["agent", "\$limit"\]/[{ token = "agent", fg = "#00FF00" }, "$limit"]/' "$(hcfg "$C")"
out="$(PARTS=herdr theme "$C")"
check "custom token unchanged" test -n "$(grep -F '{ token = "agent", fg = "#00FF00" }' "$(hcfg "$C")")"
check "note explains it" has "$out" "Sidebar agent token was customized"
check "verify: INFO (not a failure)" test -n "$(verify_design "$C" | grep -E '^  Herdr agent colors +customized token kept +\[INFO\]')"

print -- "13. scripts/herdr-standalone.sh"
new_home; S="$REPLY"
print -rl -- '#!/bin/sh' 'echo "args=$*"' 'env | grep "^HERDR_" | sort' 'echo end' > "$S/.local/bin/herdr.stub"; chmod +x "$S/.local/bin/herdr.stub"
rm "$S/.local/bin/herdr"; mv "$S/.local/bin/herdr.stub" "$S/.local/bin/herdr"
# Detached from this shell (parent becomes launchd), like a standalone Ghostty window.
( (sleep 1; HOME="$S" HERDR_ENV=1 HERDR_PANE_ID=w9:p9 HERDR_SOCKET_PATH=/nowhere.sock HERDR_CONFIG_PATH=/x/keep.toml \
   exec "$ROOT/scripts/herdr-standalone.sh" --session demo > "$S/out" 2>&1) & )
for i in {1..20}; do [[ -s "$S/out" ]] && grep -qx 'end' "$S/out" && break; sleep 0.25; done
out="$(<"$S/out")"
check "standalone window: herdr runs with the arguments" has "$out" "args=--session demo"
check "inherited HERDR_* removed, HERDR_CONFIG_PATH kept" \
  test -z "$(grep -E '^HERDR_(ENV|PANE_ID|SOCKET_PATH)=' <<< "$out")" -a -n "$(grep -Fx 'HERDR_CONFIG_PATH=/x/keep.toml' <<< "$out")"
inner="$(zsh -c 'p=$$; while (( p > 1 )); do p=$(ps -o ppid= -p $p | tr -d " "); [[ "$(ps -o comm= -p $p)" == *herdr ]] && { print yes; exit; }; done')"
if [[ "$inner" == yes ]]; then
  out="$(HOME="$S" "$ROOT/scripts/herdr-standalone.sh" 2>&1)"; rc=$?
  check "inside a real Herdr pane: refused, herdr not started" test $rc -eq 1 -a -n "$(grep -F '[STOP]' <<< "$out")" -a -z "$(grep '^args=' <<< "$out")"
else
  skipped+=("refusal inside a real Herdr pane (tests not started from a Herdr pane)")
fi
check "allow_nested is not enabled by this repository" test -z "$(grep -rn 'allow_nested *= *true' "$ROOT" --include='*.sh' --include='*.toml' --include='*.env')"

print -- "14. Wiring"
check "setup-apps.sh installs Ghostty; setup.sh requires it" \
  test -n "$(grep -Fx 'REQUIRED_APPS=(Claude Discord Ghostty)' "$ROOT/setup-apps.sh")" -a -n "$(grep -F 'CODYSSEY_REQUIRED_APPS="Claude Discord Ghostty"' "$ROOT/setup.sh")"
check "setup.sh prints how to start Ghostty + Herdr and the guide" \
  test -n "$(grep -F 'Start working: Ghostty + Herdr' "$ROOT/setup.sh")" -a -n "$(grep -F 'docs/herdr-usage-guide.md' "$ROOT/setup.sh")" -a -f "$ROOT/docs/herdr-usage-guide.md"
check "Ghostty auto-update off in the approved config" test -n "$(grep -Fx 'auto-update = off' "$ROOT/terminal/ghostty-codyssey.ghostty")"

print -- ""
for s in $skipped; do print -r -- "  SKIPPED  $s"; done
print -- "passed: $pass  failed: $fail"
(( fail == 0 ))
