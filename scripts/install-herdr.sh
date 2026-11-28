#!/bin/zsh
# Herdr terminal CLI only (the Herdr.app GUI is out of scope). The official
# installer picks the macOS x86_64/arm64 binary and checks its SHA-256 against
# the herdr.dev release manifest. Existing installs are never updated here, and
# Herdr config/sessions (~/.config/herdr) are never touched.

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/common.sh"

install_dir="$HOME/.local/bin"
herdr_bin="$install_dir/herdr"
installer_url="https://herdr.dev/install.sh"

herdr_version() {
  [[ -x "$herdr_bin" ]] || return 1
  local v
  v="$("$herdr_bin" --version 2>/dev/null | head -n 1)" || return 1
  [[ -n "$v" ]] || return 1
  print -r -- "$v"
}

if version="$(herdr_version)"; then
  skip "Herdr CLI already available: $version ($herdr_bin)"
  exit 0
fi

if [[ -e "$herdr_bin" || -L "$herdr_bin" ]]; then
  error "$herdr_bin exists but does not run; inspect it. It was not replaced."
  exit 1
fi

case "$(uname -m)" in
  x86_64|arm64) ;;
  *) error "No official Herdr macOS build for $(uname -m)."; exit 1 ;;
esac

for tool in curl sh awk shasum; do
  command -v "$tool" >/dev/null 2>&1 || { error "$tool is required to install Herdr."; exit 1; }
done

cache="$HOME/Library/Caches/codyssey-dev-bootstrap"
mkdir -p "$cache" || exit 1
work="$(mktemp -d "$cache/herdr.XXXXXX")" || exit 1
trap 'rm -rf "$work"' EXIT

# Download first, then run, so a truncated download is never executed.
if ! curl -fsSL --proto '=https' --retry 2 --max-time 60 -o "$work/install.sh" "$installer_url"; then
  error "Could not download the Herdr installer from $installer_url; nothing was installed."
  exit 1
fi
if [[ "$(head -n 1 "$work/install.sh")" != "#!/bin/sh" ]] || ! grep -qi 'sha256' "$work/install.sh"; then
  error "The Herdr installer does not look like the official one (no SHA-256 check); nothing was installed."
  exit 1
fi

install "Herdr CLI into $herdr_bin (official installer, SHA-256 verified; no sudo)"
if ! HERDR_INSTALL_DIR="$install_dir" sh "$work/install.sh"; then
  error "Herdr installer failed (download or checksum); see the message above."
  exit 1
fi

if version="$(herdr_version)"; then
  ok "Herdr CLI installed: $version ($herdr_bin)"
  exit 0
fi
error "Herdr was installed but $herdr_bin --version does not run."
exit 1
