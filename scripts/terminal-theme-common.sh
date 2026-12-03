#!/bin/zsh
# Shared helpers for the High Contrast terminal design (sourced, not executed).
# Read-only helpers only; changes are made by scripts/setup-terminal-theme.sh.

if [[ -n "${CODYSSEY_TT_COMMON_LOADED:-}" ]]; then
  return 0
fi
CODYSSEY_TT_COMMON_LOADED=1

TT_DIR="${0:A:h}"
source "$TT_DIR/common.sh"
TT_DATA_DIR="$PROJECT_ROOT/terminal"
source "$TT_DATA_DIR/high-contrast.env"

TT_FONT_DIR="$HOME/Library/Fonts"
TT_HERDR_CONFIG="${HERDR_CONFIG_PATH:-$HOME/.config/herdr/config.toml}"
TT_CLAUDE_THEME="$HOME/.claude/themes/$CLAUDE_THEME_SLUG.json"
TT_BACKUP_ROOT="$HOME/.codyssey-backups"

# --- fonts -------------------------------------------------------------------
tt_sha256() { shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'; }

# Prints OK, MISSING or MISMATCH for one installed font file.
tt_font_state() {
  local file="$TT_FONT_DIR/$1" want="$2"
  [[ -f "$file" ]] || { print MISSING; return; }
  [[ "$(tt_sha256 "$file")" == "$want" ]] && print OK || print MISMATCH
}

# --- Terminal.app profile ----------------------------------------------------
# Snapshot of Terminal preferences (cfprefsd view, safe while Terminal runs).
tt_terminal_export() { defaults export com.apple.Terminal - 2>/dev/null; }

tt_profile_exists() { # plist profile
  plutil -extract "Window Settings.$2" xml1 -o /dev/null "$1" >/dev/null 2>&1
}

# RRGGBB of an archived NSColor in a profile, or nothing.
tt_profile_color() { # plist profile key
  local b64
  b64="$(plutil -extract "Window Settings.$2.$3" raw -o - "$1" 2>/dev/null)" || return 1
  print -r -- "$b64" | base64 -D 2>/dev/null | plutil -convert xml1 -o - - 2>/dev/null |
    awk '/<key>NSRGB<\/key>/ {f=1; next}
         f { s = s $0; if ($0 ~ /<\/data>/) { gsub(/<\/?data>|[ \t]/, "", s); print s; exit } }' |
    base64 -D 2>/dev/null | tr -d '\0' |
    awk 'NF >= 3 { printf "%02X%02X%02X\n", int($1*255+0.5), int($2*255+0.5), int($3*255+0.5) }'
}

# "<font name> <size>" of a profile, or nothing. The keyed archive holds one
# NSFont: its NSSize and one name string besides the class names.
tt_profile_font() { # plist profile
  plutil -extract "Window Settings.$2.Font" raw -o - "$1" 2>/dev/null | base64 -D 2>/dev/null |
    plutil -convert xml1 -o - - 2>/dev/null |
    awk '/<key>NSSize<\/key>/ { getline; gsub(/<\/?(real|integer)>|[ \t]/, ""); size = $0; next }
         /<string>/ { v = $0; gsub(/<\/?string>|^[ \t]+|[ \t]+$/, "", v)
                      if (v != "$null" && v != "NSKeyedArchiver" && v !~ /^NS(Font|Object)$/ && name == "") name = v }
         END { if (name != "" && size != "") printf "%s %g\n", name, size; else exit 1 }'
}

tt_terminal_default() { defaults read com.apple.Terminal "Default Window Settings" 2>/dev/null; }
tt_terminal_startup() { defaults read com.apple.Terminal "Startup Window Settings" 2>/dev/null; }

# --- Herdr config.toml (plain TOML tables only) ------------------------------
# Value of `key` inside `[section]`, quotes removed, or nothing.
tt_toml_get() { # file section key
  [[ -r "$1" ]] || return 1
  awk -v sec="$2" -v key="$3" '
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_.-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { s = $0; sub(/^[ \t]*\[/, "", s); sub(/\].*$/, "", s); gsub(/[ \t]/, "", s); cur = s; next }
    cur == sec && $0 ~ "^[ \t]*" key "[ \t]*=" {
      v = $0; sub(/^[^=]*=[ \t]*/, "", v)
      if (substr(v, 1, 1) == "\"") { v = substr(v, 2); v = substr(v, 1, index(v, "\"") - 1) }
      else { sub(/[ \t]*#.*$/, "", v); sub(/[ \t]+$/, "", v) }
      print v; exit
    }' "$1"
}

tt_upper() { print -r -- "${(U)1}"; }

# `herdr config check` exits 0 even when it reports problems; its verdict is
# the output, exactly "config: ok". REPLY holds the output.
tt_herdr_config_ok() { # file
  local bin="$HOME/.local/bin/herdr"
  [[ -x "$bin" ]] || bin="$(command -v herdr 2>/dev/null)" || return 1
  REPLY="$(HERDR_CONFIG_PATH="$1" "$bin" config check 2>&1)"
  [[ "$REPLY" == "config: ok" ]]
}

# --- test isolation ------------------------------------------------------------
# Home directory of the logged-in account (from the user database, not $HOME).
tt_account_home() {
  local name="${USER:-$(id -un)}" dir=""
  [[ "$name" =~ '^[A-Za-z0-9._-]+$' ]] || return 1
  dir="$(eval "print -r -- ~$name" 2>/dev/null)"
  [[ "$dir" == /* ]] || dir="$(dscacheutil -q user -a name "$name" 2>/dev/null | awk '/^dir:/ {print $2; exit}')"
  [[ "$dir" == /* ]] && print -r -- "$dir"
}
# True only for a normal run: $HOME is the account home and no custom Herdr
# config path is set. Test runs with another HOME never touch Terminal.app
# preferences (they belong to the account) or a running Herdr server.
tt_real_environment() {
  local account
  account="$(tt_account_home)" || return 1
  [[ "${HOME:A}" == "${account:A}" && -z "${HERDR_CONFIG_PATH:-}" ]]
}
