#!/bin/zsh
# Keeps the Codyssey PATH block in ~/.zshrc complete ($HOME/.volta/bin and
# $HOME/.local/bin). A correct block is left alone (SKIP). A missing, outdated,
# incomplete or damaged block is repaired in place after a backup; every other
# line of ~/.zshrc is kept as is, in its order.
#
# This changes ~/.zshrc only. It cannot change the PATH of the terminal that
# runs setup: that terminal needs `source ~/.zshrc` (or a new terminal window).

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/common.sh"
source "$SCRIPT_DIR/zsh-path-block.sh"

zshrc="${CODYSSEY_ZSHRC:-$HOME/.zshrc}"

if [[ -e "$zshrc" && ! -f "$zshrc" ]]; then
  error "$zshrc exists but is not a regular file; not changed."
  exit 1
fi
if [[ -e "$zshrc" && ! -r "$zshrc" ]]; then
  error "$zshrc is not readable; not changed."
  exit 1
fi

zpb_plan "$zshrc"
state_before="$ZPB_STATE"
for note in $ZPB_NOTES; do print -r -- "       - $note"; done

if [[ "$ZPB_STATE" == ok ]]; then
  skip "Codyssey PATH block in ${zshrc/#$HOME/~} is complete (~/.volta/bin, ~/.local/bin)"
  exit 0
fi

# A file-size limit should give a write error we can handle, not kill the script.
trap '' XFSZ

# 1) Write the new content to a temporary file and check it. Until this has
#    succeeded, ~/.zshrc is not touched and no backup is made.
temporary="$(mktemp "${TMPDIR:-/tmp}/codyssey-zshrc.XXXXXX")" || {
  error "Could not create a temporary file in ${TMPDIR:-/tmp}; $zshrc was not changed."
  exit 1
}
trap 'rm -f "$temporary"' EXIT
expected="${(F)ZPB_OUT}"
if ! print -rl -- "${ZPB_OUT[@]}" > "$temporary"; then
  error "Could not write the temporary file $temporary; $zshrc was not changed."
  exit 1
fi
if [[ "$(<"$temporary")" != "$expected" ]]; then
  error "The temporary file $temporary does not hold the expected content (disk full?); $zshrc was not changed."
  exit 1
fi

# 2) Back up the original.
backup=""
if [[ -e "$zshrc" ]]; then
  backup="$zshrc.codyssey-backup-$(date +%Y%m%d-%H%M%S)"
  [[ -e "$backup" ]] && backup="$backup-$$"
  if ! cp -p "$zshrc" "$backup" || ! cmp -s "$zshrc" "$backup"; then
    rm -f "$backup"
    error "Could not back up $zshrc; it was not changed."
    exit 1
  fi
fi

# 3) Write into the existing file (not mv) so a symlinked ~/.zshrc and its
#    permissions stay as they are. If that fails, put the original back.
if ! cat "$temporary" > "$zshrc" || [[ "$(<"$zshrc")" != "$expected" ]]; then
  if [[ -n "$backup" ]] && cmp -s "$backup" "$zshrc"; then
    rm -f "$backup"   # nothing was written; no backup needed
    error "Could not write $zshrc (permissions?); it was not changed."
  elif [[ -n "$backup" ]] && cat "$backup" > "$zshrc" && cmp -s "$backup" "$zshrc"; then
    error "Could not write $zshrc; the original was restored (copy kept in $backup)."
  elif [[ -n "$backup" ]]; then
    error "Could not write $zshrc and could not restore it; the original is in $backup."
  else
    [[ -L "$zshrc" ]] || rm -f "$zshrc"   # it did not exist before; drop the partial file
    error "Could not write $zshrc."
  fi
  exit 1
fi

zpb_plan "$zshrc"
if [[ "$ZPB_STATE" != ok ]]; then
  error "The PATH block in $zshrc is still not correct after the update.${backup:+ The original is in $backup.}"
  exit 1
fi

[[ -n "$backup" ]] && print -r -- "       backup: ${backup/#$HOME/~}"
ok "Codyssey PATH block ($state_before -> fixed) written to ${zshrc/#$HOME/~} (applies to new terminals; run 'source ~/.zshrc' in an open one)"
