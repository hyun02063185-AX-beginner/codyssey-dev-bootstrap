#!/bin/zsh
# Tests for the ~/.zshrc PATH block (scripts/setup-zsh-path.sh) and the
# new-shell probe. Each case uses its own temporary HOME; the real ~/.zshrc is
# only read, never written. Tools from the real HOME (herdr, claude, gh, volta)
# are linked into the temporary HOME when present so a new zsh can run them.
#
#   ./tests/zsh-path.test.sh

ROOT="${0:A:h:h}"
REAL_HOME="$HOME"
source "$ROOT/scripts/zsh-path-block.sh"

pass=0 fail=0
check() {  # check "label" command...
  local label="$1"; shift
  if "$@"; then print -r -- "  PASS  $label"; (( pass++ )); else print -r -- "  FAIL  $label"; (( fail++ )); fi
}

sandbox=""
new_home() {
  sandbox="$(mktemp -d "${TMPDIR:-/tmp}/codyssey-pathtest.XXXXXX")"
  mkdir -p "$sandbox/.local/bin" "$sandbox/.volta/bin"
  local t
  for t in herdr claude gh; do
    [[ -e "$REAL_HOME/.local/bin/$t" ]] && ln -s "${REAL_HOME}/.local/bin/$t" "$sandbox/.local/bin/$t"
  done
  # Volta shims need the real Volta data; link the whole directory instead.
  [[ -d "$REAL_HOME/.volta" ]] && { rmdir "$sandbox/.volta/bin" "$sandbox/.volta"; ln -s "$REAL_HOME/.volta" "$sandbox/.volta"; }
}
in_home() { HOME="$sandbox" "$@"; }
setup_path() { HOME="$sandbox" CODYSSEY_CALLER_PATH= "$ROOT/scripts/setup-zsh-path.sh"; }
probe() { HOME="$sandbox" zpb_fresh_probe; }
probe_tool() { probe | awk -F'|' -v t="$1" '$1=="TOOL" && $2==t { print $3 }'; }
probe_path() { probe | sed -n 's/^PATH|//p'; }
sum() { shasum -a 256 "$1" | awk '{print $1}'; }
backups() { print -l -- "$sandbox"/.zshrc.codyssey-backup-*(N) | grep -c . ; }

user_lines=$'# my settings\nexport EDITOR=vim\nalias ll="ls -lG"\nPROMPT="%~ %# "'
legacy_no_local=$'# >>> codyssey-dev-bootstrap >>>\nexport VOLTA_HOME="$HOME/.volta"\nexport PATH="$VOLTA_HOME/bin:$PATH"\n# <<< codyssey-dev-bootstrap <<<'

print -- "1. New environment (no ~/.zshrc)"
new_home
check "herdr NOT found in new zsh before setup (installed file exists)" test -z "$(probe_tool herdr)" -a -x "$sandbox/.local/bin/herdr"
check "probe ignores this process's PATH (common.sh-style PATH set)" \
  zsh -c 'PATH="$1/.local/bin:$1/.volta/bin:$PATH"; source "$2/scripts/zsh-path-block.sh"; HOME="$1" zpb_fresh_probe | grep -q "^TOOL|herdr||"' _ "$sandbox" "$ROOT"
setup_path >/dev/null
check "block created" grep -Fqx "$ZPB_START" "$sandbox/.zshrc"
check "no backup when there was no file" test "$(backups)" -eq 0
check "herdr resolves to ~/.local/bin/herdr in new zsh" test "$(probe_tool herdr)" = "$sandbox/.local/bin/herdr"
check "herdr --version runs in new zsh (exit 0 + output)" zsh -c 'HOME="$1"; source "$2/scripts/zsh-path-block.sh"; zpb_fresh_probe | grep -Eq "^TOOL\|herdr\|[^|]+\|0\|.+"' _ "$sandbox" "$ROOT"
rm -rf "$sandbox"

print -- "2. Existing block already correct"
new_home
{ print -r -- "$user_lines"; print -rl -- "" "$ZPB_START" "${ZPB_BODY[@]}" "$ZPB_END"; } > "$sandbox/.zshrc"
before="$(sum "$sandbox/.zshrc")"
out="$(setup_path)"
check "reports SKIP" grep -q '^\[SKIP\]' <<< "$out"
check "file unchanged" test "$(sum "$sandbox/.zshrc")" = "$before"
check "no backup" test "$(backups)" -eq 0
rm -rf "$sandbox"

print -- "3. Existing block without ~/.local/bin (c6r3s1 shape) + user settings"
new_home
{ print -r -- "$user_lines"; print -r -- "$legacy_no_local"; print -r -- "export AFTER=1"; } > "$sandbox/.zshrc"
cp "$sandbox/.zshrc" "$sandbox/original"
check "herdr NOT found in new zsh before repair" test -z "$(probe_tool herdr)"
out="$(setup_path)"
check "reports incomplete and fixes it" grep -q 'incomplete -> fixed' <<< "$out"
check "one backup, identical to the original" cmp -s "$sandbox/original" "$sandbox"/.zshrc.codyssey-backup-*([1])
check "user lines kept, in order" test "$(grep -v -e '^# >>>' -e '^# <<<' -e 'VOLTA_HOME' -e '^path=' -e '^export PATH$' -e '^# Managed' "$sandbox/.zshrc")" = "$(print -r -- "$user_lines"; print -r -- "export AFTER=1")"
check "herdr resolves in new zsh after repair" test "$(probe_tool herdr)" = "$sandbox/.local/bin/herdr"
check "block state now ok" zsh -c 'source "$1/scripts/zsh-path-block.sh"; zpb_plan "$2/.zshrc"; [[ $ZPB_STATE == ok ]]' _ "$ROOT" "$sandbox"
rm -rf "$sandbox"

print -- "4. No duplicate PATH entries"
new_home
{ print -r -- 'export PATH="$HOME/.local/bin:$PATH"   # user line, added before the block'; print -rl -- "$ZPB_START" "${ZPB_BODY[@]}" "$ZPB_END"; } > "$sandbox/.zshrc"
p="$(probe_path)"
check "~/.local/bin once in new zsh" test "$(zpb_count_entry "$p" "$sandbox/.local/bin")" -eq 1
check "~/.volta/bin once in new zsh" test "$(zpb_count_entry "$p" "$sandbox/.volta/bin")" -eq 1
p="$(env -i HOME="$sandbox" TERM=dumb PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/zsh -l -i -c 'source ~/.zshrc; source ~/.zshrc; source ~/.zshrc; print -r -- "PATH|$PATH"' </dev/null 2>/dev/null | sed -n 's/^PATH|//p')"
check "source ~/.zshrc 3 more times: ~/.local/bin still once" test "$(zpb_count_entry "$p" "$sandbox/.local/bin")" -eq 1
check "source ~/.zshrc 3 more times: ~/.volta/bin still once" test "$(zpb_count_entry "$p" "$sandbox/.volta/bin")" -eq 1
check "~/.local/bin is first, ~/.volta/bin second" test "${${(s/:/)p}[1]}:${${(s/:/)p}[2]}" = "$sandbox/.local/bin:$sandbox/.volta/bin"
rm -rf "$sandbox"

print -- "5. Damaged blocks"
new_home
print -rl -- "export A=1" "$ZPB_START" "$ZPB_LEGACY_VOLTA_HOME" "$ZPB_LEGACY_VOLTA_PATH" "export MINE=1" "alias g=git" > "$sandbox/.zshrc"
setup_path >/dev/null
check "unterminated block: lines after it kept" test "$(tail -n 2 "$sandbox/.zshrc")" = $'export MINE=1\nalias g=git'
check "unterminated block: exactly one start and one end marker" test "$(grep -cFx "$ZPB_START" "$sandbox/.zshrc"):$(grep -cFx "$ZPB_END" "$sandbox/.zshrc")" = "1:1"
print -rl -- "$ZPB_START" "$ZPB_LEGACY_LOCAL_PATH" "custom_inside=1" "$ZPB_END" "export B=2" "$ZPB_START" "$ZPB_LEGACY_VOLTA_PATH" "$ZPB_END" > "$sandbox/.zshrc"
setup_path >/dev/null
check "duplicate blocks merged into one" test "$(grep -cFx "$ZPB_START" "$sandbox/.zshrc")" -eq 1
check "foreign line inside block kept" grep -Fqx "custom_inside=1" "$sandbox/.zshrc"
check "line between blocks kept" grep -Fqx "export B=2" "$sandbox/.zshrc"
rm -rf "$sandbox"

print -- "6. Symlinked ~/.zshrc stays a symlink"
new_home
print -r -- "$user_lines" > "$sandbox/dotfiles-zshrc"
ln -s "$sandbox/dotfiles-zshrc" "$sandbox/.zshrc"
setup_path >/dev/null
check "still a symlink" test -L "$sandbox/.zshrc"
check "target got the block" grep -Fqx "$ZPB_START" "$sandbox/dotfiles-zshrc"
rm -rf "$sandbox"

print -- "7. Repeated runs give the same result"
new_home
{ print -r -- "$user_lines"; print -r -- "$legacy_no_local"; } > "$sandbox/.zshrc"
setup_path >/dev/null
first="$(sum "$sandbox/.zshrc")"; nb="$(backups)"
out2="$(setup_path)"; out3="$(setup_path)"
check "2nd and 3rd run SKIP" test "$(grep -c '^\[SKIP\]' <<< "$out2"$'\n'"$out3")" -eq 2
check "file identical after 2nd/3rd run" test "$(sum "$sandbox/.zshrc")" = "$first"
check "no extra backups" test "$(backups)" -eq "$nb"
rm -rf "$sandbox"

print -- "8. Temporary file cannot be written: ~/.zshrc is not changed"
new_home
mkdir -p "$sandbox/tmp"
{ print -r -- "$user_lines"; print -r -- "$legacy_no_local"; } > "$sandbox/.zshrc"
before="$(sum "$sandbox/.zshrc")"
# File-size limit 0: mktemp can create the (empty) file, every write to it fails.
out="$( (ulimit -f 0; HOME="$sandbox" TMPDIR="$sandbox/tmp" "$ROOT/scripts/setup-zsh-path.sh") 2>&1 )"; rc=$?
check "exits with failure" test "$rc" -ne 0
check "reports the temporary file write error" grep -q 'Could not write the temporary file' <<< "$out"
check "~/.zshrc unchanged" test "$(sum "$sandbox/.zshrc")" = "$before"
check "no backup made" test "$(backups)" -eq 0
check "no temporary file left behind" test -z "$(print -l -- "$sandbox"/tmp/*(N))"
out="$(HOME="$sandbox" TMPDIR="$sandbox/no-such-dir" "$ROOT/scripts/setup-zsh-path.sh" 2>&1)"; rc=$?
check "temporary file cannot be created: fails, ~/.zshrc unchanged, no backup" \
  test "$rc" -ne 0 -a "$(sum "$sandbox/.zshrc")" = "$before" -a "$(backups)" -eq 0
rm -rf "$sandbox"

print -- "9. ~/.zshrc itself cannot be written"
new_home
{ print -r -- "$user_lines"; print -r -- "$legacy_no_local"; } > "$sandbox/.zshrc"
chmod 444 "$sandbox/.zshrc"
before="$(sum "$sandbox/.zshrc")"
out="$(setup_path 2>&1)"; rc=$?
check "exits with failure and says it was not changed" test "$rc" -ne 0 -a -n "$(grep 'it was not changed' <<< "$out")"
check "~/.zshrc unchanged" test "$(sum "$sandbox/.zshrc")" = "$before"
check "no leftover backup" test "$(backups)" -eq 0
chmod 644 "$sandbox/.zshrc"
rm -rf "$sandbox"

print -- "10. New-shell check uses the exit code of --version"
new_home
rm -f "$sandbox/.local/bin/gh" "$sandbox/.local/bin/claude" "$sandbox/.local/bin/herdr"
print -rl -- '#!/bin/sh' 'echo "gh version 9.9.9"' 'exit 3' > "$sandbox/.local/bin/gh"         # output, but fails
print -rl -- '#!/bin/sh' 'exit 0' > "$sandbox/.local/bin/claude"                             # succeeds, no output
print -rl -- '#!/bin/sh' 'echo "herdr 0.0.0-test"' 'exit 0' > "$sandbox/.local/bin/herdr"     # works
chmod +x "$sandbox/.local/bin/"{gh,claude,herdr}
print -rl -- "$ZPB_START" "${ZPB_BODY[@]}" "$ZPB_END" > "$sandbox/.zshrc"
p="$(probe)"
tool_line() { awk -F'|' -v t="$1" '$1=="TOOL" && $2==t' <<< "$p"; }
check "gh: probe records exit code 3" test "$(tool_line gh | cut -d'|' -f4)" = 3
check "gh: output alone is not enough (not ok)" zsh -c 'source "$1/scripts/zsh-path-block.sh"; ! zpb_tool_ok 3 "gh version 9.9.9"' _ "$ROOT"
check "claude: exit 0 without output is not ok" test "$(tool_line claude | cut -d'|' -f4,5)" = "0|"
check "herdr: exit 0 with output is ok" test "$(tool_line herdr | cut -d'|' -f4,5)" = "0|herdr 0.0.0-test"
v="$(HOME="$sandbox" CODYSSEY_SKIP_TERMINAL_THEME=1 "$ROOT/verify.sh" 2>&1 | sed -n '/^New zsh/,/^Current terminal/p')"
check "verify.sh: gh FAIL with the exit code" grep -Eq "gh .*'--version' exited 3 +\[FAIL\]" <<< "$v"
check "verify.sh: claude FAIL (no output)" grep -Eq "claude .*printed nothing +\[FAIL\]" <<< "$v"
check "verify.sh: herdr OK" grep -Eq "herdr .*herdr 0.0.0-test +\[OK\]" <<< "$v"
rm -rf "$sandbox"

print -- ""
print -- "passed: $pass  failed: $fail"
(( fail == 0 ))
