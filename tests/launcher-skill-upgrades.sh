#!/usr/bin/env bash
set -euo pipefail

old=$1
shift
for launcher in "$@"; do
  command=${launcher##*/}
  export HOME="$TMPDIR/$command home"
  dir=$HOME/.agents/skills
  mkdir -p "$dir/my-skill"
  ln -s "$old/prose-craft" "$dir/prose-craft"
  ln -s "$old/avoid-ai-writing" "$dir/avoid-ai-writing"
  ln -s "${old%/*}/00000000000000000000000000000000-agent-skills-tree/gone" "$dir/gone"
  ln -s "$old/prose-craft" "$dir/my-alias"
  ln -s "$HOME/missing-custom-skill" "$dir/custom"
  touch "$dir/my-file"

  for pass in 1 2; do
    "$launcher" --version
    [[ ! -L $dir/prose-craft && ! -L $dir/gone ]]
    [[ -f $dir/avoid-ai-writing/references/prose-craft.md ]]
    [[ $(readlink "$dir/my-alias") == "$old/prose-craft" ]]
    [[ $(readlink "$dir/custom") == "$HOME/missing-custom-skill" ]]
    [[ -d $dir/my-skill && -f $dir/my-file ]]
    if [[ $command == pi ]]; then
      [[ ! -e $dir/brainstorming ]] # Pi loads new skills from its plugin.
    else
      [[ -f $dir/brainstorming/SKILL.md ]]
    fi
    echo "$command upgrade pass $pass"
  done

  # A whole-directory symlink is not launcher-managed, even when writable.
  mv "$dir" "$HOME/managed skills"
  ln -s "$old/prose-craft" "$HOME/managed skills/prose-craft"
  ln -s "$HOME/managed skills" "$dir"
  "$launcher" --version
  [[ $(readlink "$dir") == "$HOME/managed skills" && -L $dir/prose-craft ]]
done
