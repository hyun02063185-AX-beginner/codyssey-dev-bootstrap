#!/bin/zsh
# Tests for scripts/install-herdr-agent-usage.sh and the Agent Usage section of
# verify.sh. Every case runs with `env -i` in its own temporary HOME, so no
# HERDR_* session variable is inherited and the user's running Herdr server is
# never reached. The only server used is a headless one started (and stopped)
# for this test's own HOME. Needs network (GitHub) for the install cases.
#
# HOMEs live under /tmp with short names: Herdr's socket path must fit in the
# 104-byte limit of a Unix socket address.
#
#   ./tests/herdr-usage.test.sh

ROOT="${0:A:h:h}"
HERDR_REAL="$HOME/.local/bin/herdr"
source "$ROOT/versions.env"
[[ -x "$HERDR_REAL" ]] || { print -- "Herdr CLI not found at $HERDR_REAL"; exit 1; }

hau_json() { local v; v="$(plutil -extract "$2" raw -o - - <<< "$1" 2>/dev/null)" && print -r -- "$v"; }
pass=0 fail=0
check() {
  local label="$1"; shift
  if "$@"; then print -r -- "  PASS  $label"; (( pass++ )); else print -r -- "  FAIL  $label"; (( fail++ )); fi
}
has() { grep -Fq -- "$2" <<< "$1"; }    # has "$output" "text"

homes=()
servers=()
new_home() {
  REPLY="$(mktemp -d /tmp/cdyt.XXXXXX)" || exit 1
  mkdir -p "$REPLY/.local/bin" && ln -s "$HERDR_REAL" "$REPLY/.local/bin/herdr"
  homes+=("$REPLY")
}
cleanup() {
  local h
  for h in $servers; do in_home "$h" herdr server stop >/dev/null 2>&1; done
  for h in $homes; do chmod -R u+w "$h" 2>/dev/null; rm -rf "$h"; done
}
trap cleanup EXIT

# in_home HOME cmd...: clean environment; PATH starts with $EXTRA_PATH when set.
in_home() {
  local h="$1"; shift
  env -i HOME="$h" USER="${USER:-}" LOGNAME="${LOGNAME:-}" TMPDIR="${TMPDIR:-/tmp}" LANG=en_US.UTF-8 \
    PATH="${EXTRA_PATH:+$EXTRA_PATH:}$h/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    ${CODYSSEY_HERDR_USAGE_PARTS:+CODYSSEY_HERDR_USAGE_PARTS="$CODYSSEY_HERDR_USAGE_PARTS"} \
    ${CODYSSEY_HERDR_TEST_SERVER:+CODYSSEY_HERDR_TEST_SERVER=1} \
    ${CODYSSEY_SKIP_HERDR_USAGE:+CODYSSEY_SKIP_HERDR_USAGE=1} \
    ${CODYSSEY_THEME_PARTS:+CODYSSEY_THEME_PARTS="$CODYSSEY_THEME_PARTS"} \
    "$@"
}
installer() { local h="$1"; shift; in_home "$h" "$ROOT/scripts/install-herdr-agent-usage.sh" "$@" 2>&1; }
cfg_of() { print -r -- "$1/.config/herdr/config.toml"; }
sum() { [[ -f "$1" ]] && shasum -a 256 "$1" | awk '{print $1}' || print absent; }
backups() { print -l -- "$1"/.codyssey-backups/herdr-agent-usage-*(N/) | grep -c . ; }
plugin_json() { in_home "$1" herdr plugin list --json 2>/dev/null; }
plugin_field() { hau_json "$(plugin_json "$1")" "result.plugins.0.$2"; }
config_ok() { [[ "$(in_home "$1" env HERDR_CONFIG_PATH="$(cfg_of "$1")" herdr config check 2>&1)" == "config: ok" ]]; }
start_server() {
  (in_home "$1" herdr server > "$1/server.log" 2>&1 &)
  servers+=("$1")
  local i; for i in {1..40}; do in_home "$1" herdr status server 2>/dev/null | grep -q '^status: running' && return 0; sleep 0.25; done
  return 1
}

# --------------------------------------------------------------------------------
print -- "1. New install (no Herdr server, no config file)"
new_home; A="$REPLY"
out="$(installer "$A")"; rc=$?
check "exit 0" test $rc -eq 0
check "plugin installed from $HERDR_AGENT_USAGE_REPO@$HERDR_AGENT_USAGE_REF" \
  test "$(plugin_field "$A" source.kind)/$(plugin_field "$A" source.owner)/$(plugin_field "$A" source.repo)@$(plugin_field "$A" source.requested_ref)" = "github/$HERDR_AGENT_USAGE_REPO@$HERDR_AGENT_USAGE_REF"
check "plugin enabled" test "$(plugin_field "$A" enabled)" = true
root="$(plugin_field "$A" plugin_root)"
asset="usagebar-darwin-$( [[ "$(uname -m)" == arm64 ]] && print arm64 || print amd64 )"
want_sha="$(curl -fsSL "https://github.com/$HERDR_AGENT_USAGE_REPO/releases/download/$HERDR_AGENT_USAGE_REF/SHA256SUMS" | awk -v a="$asset" '$2 == a {print $1}')"
check "binary is the release $asset (SHA-256 = release SHA256SUMS)" test -n "$want_sha" -a "$(sum "$root/bin/usagebar")" = "$want_sha"
check "binary runs: usagebar $HERDR_AGENT_USAGE_REF" test "$("$root/bin/usagebar" version 2>/dev/null)" = "usagebar $HERDR_AGENT_USAGE_REF"
check "setup left for later (test HOME, server not contacted)" has "$out" "[MANUAL] Test HOME"
check "config created with sidebar and both keybindings" \
  test "$(grep -c -e '^\[ui.sidebar.agents\]$' -e '^command = "usagebar.open-limits"$' -e '^command = "usagebar.refresh"$' "$(cfg_of "$A")")" -eq 3
check "config passes herdr config check" config_ok "$A"
check "backup marks that there was no config" test -f "$A"/.codyssey-backups/herdr-agent-usage-*/config.absent(N[1])
check "no toast config written" test -z "$(grep -F '[ui.toast' "$(cfg_of "$A")")"

print -- "2. Existing install: SKIP, repeated runs change nothing"
commit="$(plugin_field "$A" source.resolved_commit)"; c1="$(sum "$(cfg_of "$A")")"; b1="$(backups "$A")"
out="$(installer "$A")"; out2="$(installer "$A")"
check "plugin SKIP" has "$out" "[SKIP] Agent Usage already installed"
check "sidebar and keys SKIP" test "$(grep -c '^\[SKIP\]' <<< "$out2")" -ge 4
check "plugin not reinstalled (same commit, same root)" test "$(plugin_field "$A" source.resolved_commit):$(plugin_field "$A" plugin_root)" = "$commit:$root"
check "config unchanged, no new backup" test "$(sum "$(cfg_of "$A")"):$(backups "$A")" = "$c1:$b1"
check "no duplicate tables or keys" test "$(grep -c -e '^\[ui.sidebar.agents\]$' -e '^key = "ctrl+shift+[um]"$' "$(cfg_of "$A")")" -eq 3

print -- "3. verify.sh is read-only and separates install from setup"
snap() { (cd "$1" && find .config .local -type f ! -name '.plugins.lock' ! -name '*.log' -exec shasum {} + 2>/dev/null | sort); }
s1="$(snap "$A")"
v="$(in_home "$A" env CODYSSEY_SKIP_TERMINAL_THEME=1 "$ROOT/verify.sh" 2>&1 | sed -n '/^Herdr Agent Usage/,/^Terminal Design/p')"
check "Plugin/Enabled/Binary OK" test "$(grep -cE '^  (Plugin|Enabled|Binary) .*\[OK\]$' <<< "$v")" -eq 3
check "Setup pending is MANUAL (not a failure)" grep -Eq '^  Setup .*\[MANUAL\]$' <<< "$v"
check "Sidebar, both keys, config check OK" test "$(grep -cE '^  (Sidebar|Key ctrl\+shift\+[um]|Config check) .*\[OK\]$' <<< "$v")" -eq 4
check "usage numbers reported separately (INFO)" grep -Eq '^  Usage numbers .*\[INFO\]$' <<< "$v"
check "no file created or changed by verify.sh" test "$(snap "$A")" = "$s1"

print -- "4. Herdr server running: setup action checked via plugin log and config file"
check "test server started (own HOME only)" start_server "$A"
out="$(CODYSSEY_HERDR_TEST_SERVER=1 installer "$A")"; rc=$?
check "setup OK with plugin log id" test $rc -eq 0 -a -n "$(grep -E '^\[OK\] Agent Usage set up \(plugin log plugin-log-[0-9]+: succeeded\)' <<< "$out")"
check "plugin config created" test -f "$A/.config/herdr/plugins/config/usagebar/config.toml"
logs1="$(in_home "$A" herdr plugin log list --plugin usagebar --limit 50 | grep -o '"action_id":"setup"' | grep -c .)"
out="$(CODYSSEY_HERDR_TEST_SERVER=1 installer "$A")"
logs2="$(in_home "$A" herdr plugin log list --plugin usagebar --limit 50 | grep -o '"action_id":"setup"' | grep -c .)"
check "already initialized: SKIP, setup not run again" test -n "$(has "$out" "[SKIP] Agent Usage already set up" && print y)" -a "$logs1" = "$logs2"
v="$(in_home "$A" env CODYSSEY_SKIP_TERMINAL_THEME=1 CODYSSEY_HERDR_TEST_SERVER=1 "$ROOT/verify.sh" 2>&1)"
check "verify.sh: Setup OK" grep -Eq '^  Setup .*\[OK\]$' <<< "$v"

print -- "5. Setup action failure is reported, not hidden as MANUAL"
pc="$A/.config/herdr/plugins/config/usagebar"
rm -f "$pc/config.toml"; chmod 555 "$pc"
out="$(CODYSSEY_HERDR_TEST_SERVER=1 installer "$A")"; rc=$?
check "exit 1 with a setup failure message" test $rc -eq 1 -a -n "$(grep -E 'usagebar.setup (failed|did not finish)' <<< "$out")"
v="$(in_home "$A" env CODYSSEY_SKIP_TERMINAL_THEME=1 CODYSSEY_HERDR_TEST_SERVER=1 "$ROOT/verify.sh" 2>&1)"
check "verify.sh: Setup FAIL" grep -Eq '^  Setup .*\[FAIL\]$' <<< "$v"
chmod 755 "$pc"
out="$(CODYSSEY_HERDR_TEST_SERVER=1 installer "$A")"
check "after fixing the cause, setup succeeds" has "$out" "[OK] Agent Usage set up"
in_home "$A" herdr server stop >/dev/null 2>&1; servers=()

print -- "6. No Herdr server: install stays, setup is MANUAL REQUIRED (not a failure)"
mv "$pc/config.toml" "$A/plugin-config.saved"
out="$(CODYSSEY_HERDR_USAGE_PARTS="plugin setup" CODYSSEY_HERDR_TEST_SERVER=1 installer "$A")"; rc=$?
check "exit 0, plugin SKIP" test $rc -eq 0 -a -n "$(grep -F '[SKIP] Agent Usage already installed' <<< "$out")"
check "setup: MANUAL REQUIRED with the command to run" test -n "$(grep -F '[MANUAL REQUIRED] No Herdr server is running' <<< "$out")" -a -n "$(grep -F 'herdr plugin action invoke usagebar.setup' <<< "$out")"
v="$(in_home "$A" env CODYSSEY_SKIP_TERMINAL_THEME=1 CODYSSEY_HERDR_TEST_SERVER=1 "$ROOT/verify.sh" 2>&1)"
check "verify.sh: Setup MANUAL, Plugin OK" test -n "$(grep -E '^  Setup .*\[MANUAL\]$' <<< "$v")" -a -n "$(grep -E '^  Plugin .*\[OK\]$' <<< "$v")"
mv "$A/plugin-config.saved" "$pc/config.toml"

print -- "7. Plugin id taken by a local link: not touched"
new_home; L="$REPLY"
cp -R "$root" "$L/linked-usagebar"
in_home "$L" herdr plugin link "$L/linked-usagebar" >/dev/null 2>&1
out="$(installer "$L")"; rc=$?
check "WARN and exit 0" test $rc -eq 0 -a -n "$(grep -F "[WARN] Plugin id 'usagebar' is taken by local link" <<< "$out")"
check "still the local link" test "$(plugin_field "$L" source.kind)" = local
check "no install attempted" test -z "$(grep -F '[INSTALL] Agent Usage' <<< "$out")"
v="$(in_home "$L" env CODYSSEY_SKIP_TERMINAL_THEME=1 "$ROOT/verify.sh" 2>&1)"
check "verify.sh: Plugin WARN (not managed by setup)" grep -Eq '^  Plugin .*not managed by setup\) \[WARN\]$' <<< "$v"

print -- "8. Download failure: install aborted, nothing registered"
new_home; F="$REPLY"; mkdir -p "$F/shim"
cat > "$F/shim/curl" <<'EOF'
#!/bin/sh
for a in "$@"; do case "$a" in *releases/download/*) echo "curl: (6) Could not resolve host (test shim)" >&2; exit 6 ;; esac; done
exec /usr/bin/curl "$@"
EOF
cat > "$F/shim/gh" <<'EOF'
#!/bin/sh
[ "$1" = release ] && { echo "gh: network blocked (test shim)" >&2; exit 1; }
exit 1
EOF
chmod +x "$F/shim/curl" "$F/shim/gh"
out="$(EXTRA_PATH="$F/shim" CODYSSEY_HERDR_USAGE_PARTS=plugin installer "$F")"; rc=$?
check "exit 1, install failure reported" test $rc -eq 1 -a -n "$(grep -F 'herdr plugin install failed' <<< "$out")"
check "plugin hook explains it (release asset not fetched)" has "$out" "does not publish"
check "plugin not registered" test -z "$(plugin_field "$F" plugin_id)"

print -- "9. Checksum mismatch: binary refused, nothing registered"
new_home; C="$REPLY"; mkdir -p "$C/shim"
cat > "$C/shim/curl" <<'EOF'
#!/bin/sh
out=""; url=""; prev=""
for a in "$@"; do [ "$prev" = "-o" ] && out="$a"; case "$a" in https://*) url="$a" ;; esac; prev="$a"; done
case "$url" in
  *releases/download/*/SHA256SUMS) exec /usr/bin/curl "$@" ;;
  *releases/download/*) printf 'tampered binary\n' > "$out"; exit 0 ;;
esac
exec /usr/bin/curl "$@"
EOF
cp "$F/shim/gh" "$C/shim/gh"; chmod +x "$C/shim/curl" "$C/shim/gh"
out="$(EXTRA_PATH="$C/shim" CODYSSEY_HERDR_USAGE_PARTS=plugin installer "$C")"; rc=$?
check "exit 1, checksum mismatch reported" test $rc -eq 1 -a -n "$(grep -F 'does not match SHA256SUMS' <<< "$out")"
check "plugin not registered" test -z "$(plugin_field "$C" plugin_id)"

# --- config-only cases (no network) -----------------------------------------------
export CODYSSEY_HERDR_USAGE_PARTS=config
print -- "10. High Contrast theme kept; theme step afterwards keeps the usage settings"
new_home; T="$REPLY"; mkdir -p "$T/.config/herdr"
print -rl -- 'onboarding = false' '' '[theme]' 'name = "catppuccin"' '' '[theme.custom]' 'text = "#F5F5FA"' > "$(cfg_of "$T")"
cp "$(cfg_of "$T")" "$T/orig.toml"
installer "$T" >/dev/null
check "original lines unchanged (only additions)" test -z "$(diff "$T/orig.toml" "$(cfg_of "$T")" | grep '^<')"
out="$(CODYSSEY_THEME_PARTS=herdr in_home "$T" "$ROOT/scripts/setup-terminal-theme.sh" 2>&1)"
source "$ROOT/terminal/high-contrast.env"
check "theme step then fills [theme.custom] in place" test "$(grep -c '^\[theme.custom\]$' "$(cfg_of "$T")")" -eq 1 -a -n "$(grep -F "${${HERDR_THEME_CUSTOM[-1]}%%=*} = " "$(cfg_of "$T")")"
check "usage sidebar and keys still in place" test -n "$(installer "$T" | grep -F 'Sidebar already shows')" -a "$(grep -c 'usagebar\.' "$(cfg_of "$T")")" -eq 2
check "config passes herdr config check" config_ok "$T"

print -- "11. Existing sidebar layout kept, items merged without duplicates"
new_home; S="$REPLY"; mkdir -p "$S/.config/herdr"
cat > "$(cfg_of "$S")" <<'EOF'
[ui.sidebar.agents]
row_gap = 1
rows = [
  ["state_icon", "tab", "pane"],   # my title row
  ["agent", { token = "$cache_mid", fg = "#e0af68" }],
  ["$provider"]
]

[ui.sidebar.agents.rows_by_agent]
claude = [["state_icon", "$title"], ["agent"]]
codex = [
  ["agent", "$limit_high"],
]
opencode = [["agent"]]
EOF
installer "$S" >/dev/null
f="$(cfg_of "$S")"
check "title row with its comment untouched" grep -Fqx '  ["state_icon", "tab", "pane"],   # my title row' "$f"
check "\$limit added to the agent row, inline table kept" grep -Fqx '  ["agent", { token = "$cache_mid", fg = "#e0af68" }, "$limit"],' "$f"
check "\$context row added once" test "$(grep -c '"\$context"' "$f")" -eq 3
check "other rows and row_gap kept" test -n "$(grep -Fx '  ["$provider"]' "$f")" -a -n "$(grep -Fx 'row_gap = 1' "$f")"
check "claude override merged" grep -Fq '["agent", "$limit"]' "$f"
check "codex: \$limit_high counts as limit (no extra \$limit)" test -z "$(sed -n '/^codex = \[/,/^\]/p' "$f" | grep -F '"$limit"')"
check "opencode override untouched" grep -Fqx 'opencode = [["agent"]]' "$f"
check "one [ui.sidebar.agents] table" test "$(grep -c '^\[ui.sidebar.agents\]$' "$f")" -eq 1
check "config passes herdr config check" config_ok "$S"
c1="$(sum "$f")"; installer "$S" >/dev/null
check "second run: no change" test "$(sum "$f")" = "$c1"

print -- "12. Keybinding conflicts are not overwritten"
new_home; K="$REPLY"; mkdir -p "$K/.config/herdr"
print -rl -- '[[keys.command]]' 'key = "ctrl+shift+u"' 'type = "shell"' 'command = "echo mine"' > "$(cfg_of "$K")"
out="$(installer "$K")"; rc=$?
check "WARN for ctrl+shift+u, exit 0" test $rc -eq 0 -a -n "$(grep -F '[WARN] ctrl+shift+u is already used' <<< "$out")"
check "user binding kept, open-limits not bound" test -n "$(grep -Fx 'command = "echo mine"' "$(cfg_of "$K")")" -a -z "$(grep -F 'usagebar.open-limits' "$(cfg_of "$K")")"
check "ctrl+shift+m still added" grep -Fq 'usagebar.refresh' "$(cfg_of "$K")"
check "manual step explained" has "$out" "[MANUAL] Bind usagebar.open-limits yourself"
v="$(in_home "$K" env CODYSSEY_SKIP_TERMINAL_THEME=1 "$ROOT/verify.sh" 2>&1)"
check "verify.sh: conflict is WARN" grep -Eq '^  Key ctrl\+shift\+u .*\[WARN\]$' <<< "$v"

print -- "13. Invalid existing config: not touched"
new_home; I="$REPLY"; mkdir -p "$I/.config/herdr"
print -rl -- '[ui.sidebar.agents]' 'rows = [["bogus_token"]]' > "$(cfg_of "$I")"
c1="$(sum "$(cfg_of "$I")")"
out="$(installer "$I")"; rc=$?
check "exit 1 with config check problems" test $rc -eq 1 -a -n "$(grep -F 'current Herdr config has problems' <<< "$out")"
check "file unchanged, no backup" test "$(sum "$(cfg_of "$I")"):$(backups "$I")" = "$c1:0"

print -- "14. Write failures and restore"
new_home; W="$REPLY"; mkdir -p "$W/.config/herdr"
print -rl -- '[theme]' 'name = "catppuccin"' > "$(cfg_of "$W")"; chmod 444 "$(cfg_of "$W")"
c1="$(sum "$(cfg_of "$W")")"
out="$(installer "$W")"; rc=$?
check "read-only config: exit 1, 'not changed', file and backups untouched" \
  test $rc -eq 1 -a -n "$(grep -F 'it was not changed' <<< "$out")" -a "$(sum "$(cfg_of "$W")"):$(backups "$W")" = "$c1:0"
chmod 644 "$(cfg_of "$W")"
out="$( (ulimit -f 0; installer "$W") )"; rc=$?
check "temporary file cannot be written: exit 1, file unchanged, no backup, no temp left" \
  test $rc -eq 1 -a "$(sum "$(cfg_of "$W")"):$(backups "$W")" = "$c1:0" -a -z "$(print -l "$W"/.config/herdr/.config.toml.codyssey.*(N))"
installer "$W" >/dev/null
check "normal run changes it" test "$(sum "$(cfg_of "$W")")" != "$c1"
out="$(installer "$W" restore)"
check "restore brings the original back byte for byte" test "$(sum "$(cfg_of "$W")")" = "$c1"

print -- "15. Sidebar written as dotted keys: left alone, keys still added"
new_home; D="$REPLY"; mkdir -p "$D/.config/herdr"
print -rl -- '[ui]' 'sidebar.agents.rows = [["agent"]]' > "$(cfg_of "$D")"
out="$(installer "$D")"
check "WARN + manual step, sidebar line unchanged" test -n "$(grep -F '[MANUAL] Sidebar:' <<< "$out")" -a -n "$(grep -Fx 'sidebar.agents.rows = [["agent"]]' "$(cfg_of "$D")")"
check "no second sidebar table, config valid" test -z "$(grep -F '[ui.sidebar.agents]' "$(cfg_of "$D")")" -a -n "$(config_ok "$D" && print y)"

print -- "16. Skip option"
unset CODYSSEY_HERDR_USAGE_PARTS
new_home; K2="$REPLY"
out="$(CODYSSEY_SKIP_HERDR_USAGE=1 installer "$K2")"
check "CODYSSEY_SKIP_HERDR_USAGE=1: SKIP, nothing created" test -n "$(has "$out" '[SKIP] Herdr Agent Usage skipped' && print y)" -a ! -e "$K2/.config"
check "bootstrap.sh runs the step after the Herdr skill and before the theme" \
  test "$(grep -n -e 'setup-herdr-skill.sh' -e 'install-herdr-agent-usage.sh' -e 'setup-terminal-theme.sh"' "$ROOT/bootstrap.sh" | cut -d: -f1 | tr '\n' ' ')" = "$(grep -n -e 'setup-herdr-skill.sh' -e 'install-herdr-agent-usage.sh' -e 'setup-terminal-theme.sh"' "$ROOT/bootstrap.sh" | cut -d: -f1 | sort -n | tr '\n' ' ')"

print -- ""
print -- "passed: $pass  failed: $fail"
(( fail == 0 ))
