#!/usr/bin/env bash
set -euo pipefail

# The shared launchers install individual links. Pi already loads its package
# directly, so it only reconciles links left by a previous launcher.
tree=$1
mode=$2
dir=$HOME/.agents/skills
[[ ! -L $dir ]] || exit 0  # Home Manager owns the whole tree.

if [[ $mode == install ]]; then
  mkdir -p "$dir"
fi
shopt -s nullglob
for link in "$dir"/*; do
  [[ -L $link ]] || continue
  target=$(readlink -- "$link") || continue
  name=${link##*/}
  [[ $target != "$tree/$name" ]] || continue

  # Match the literal target written by the launcher, not its realpath: the
  # old store path may already have been collected. An alias is not ours.
  parent=${target%/*}
  generation=${parent##*/}
  [[ $generation =~ ^[0-9abcdfghijklmnpqrsvwxyz]{32}-agent-skills-tree$ ]] || continue
  [[ $target == "${tree%/*}/$generation/$name" ]] || continue
  if [[ -e $tree/$name ]]; then
    ln -sfnT -- "$tree/$name" "$link"
  else
    unlink -- "$link"
  fi
done

if [[ $mode == install ]]; then
  for skill in "$tree"/*; do
    link=$dir/${skill##*/}
    if [[ ! -e $link && ! -L $link ]]; then
      ln -s -- "$skill" "$link"
    fi
  done
fi
