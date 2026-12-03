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

backup=""
if [[ -e "$zshrc" ]]; then
  backup="$zshrc.codyssey-backup-$(date +%Y%m%d-%H%M%S)"
  [[ -e "$backup" ]] && backup="$backup-$$"
  if ! cp -p "$zshrc" "$backup"; then
    error "Could not back up $zshrc; not changed."
    exit 1
  fi
fi

temporary="$(mktemp "${TMPDIR:-/tmp}/codyssey-zshrc.XXXXXX")" || {
  error "Could not prepare a temporary copy of $zshrc; not changed."
  exit 1
}
print -rl -- "${ZPB_OUT[@]}" > "$temporary"

# Write into the existing file (not mv) so a symlinked ~/.zshrc and its
# permissions stay as they are.
if ! cat "$temporary" > "$zshrc"; then
  rm -f "$temporary"
  error "Could not write $zshrc.${backup:+ The original is in $backup.}"
  exit 1
fi
rm -f "$temporary"

zpb_plan "$zshrc"
if [[ "$ZPB_STATE" != ok ]]; then
  error "The PATH block in $zshrc is still not correct after the update.${backup:+ The original is in $backup.}"
  exit 1
fi

[[ -n "$backup" ]] && print -r -- "       backup: ${backup/#$HOME/~}"
ok "Codyssey PATH block ($state_before -> fixed) written to ${zshrc/#$HOME/~} (applies to new terminals; run 'source ~/.zshrc' in an open one)"
