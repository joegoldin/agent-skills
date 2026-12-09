---
name: finishing-a-development-branch
description: Integrate or retire a finished branch or jj stack and manage GitHub PR descriptions. Use when opening a PR, editing its description or attaching screenshots, merging, discarding a branch, or cleaning up its workspace.
---

# Finishing a Development Branch

Done means the user's chosen outcome is carried out and only a workspace this
workflow created is removed. Merging requires passing checks on the integrated
result; a draft PR may carry explicitly listed failures or missing checks.

## 1. Check the tests

Use existing verification evidence when it covers the required gates on the exact
source, inputs and environment being integrated; otherwise run the missing checks.
The [verification record](../subagent-driven-development/verification.md) describes
what makes evidence reusable. A branch name or a worker's summary is not enough.
If a required merge check fails, is skipped or cannot run, report it and leave
the merge blocked. When the user has authorized a PR, open it as a draft with
the failed or missing checks listed. CI and review can proceed there.

## 2. Work out where you are

- **jj repository** (`.jj/` exists): find the change stack (`jj log -r
  'trunk()..@'`) and whether you are in a secondary workspace (`.jj/repo` is a
  file there, a directory in the default one).
- **git**: compare `git rev-parse --git-dir` with `--git-common-dir` (both
  resolved with `pwd -P`). If they differ you are in a linked worktree. Check
  whether HEAD is on a branch or detached; a detached worktree is managed by
  the harness.

Find the base: usually `trunk()` in jj, or `git merge-base HEAD main` (or
`master`) in git. If it is unclear, ask.

## 3. Choose the outcome

The outcomes are merging into the base locally, pushing and opening a pull
request, keeping the work as it is, and discarding it. When the user has
already said which they want, do that. Otherwise ask, briefly. A detached
worktree can't be merged locally; it can be pushed as a new branch, kept or
discarded.

Pushing, opening a PR and deleting a branch reach outside the session or
destroy work, so they need the user's go-ahead.

## 4. Carry it out

**Merge locally.** Merge first and check the result before removing anything.

```bash
# jj: rebase the stack onto the base and move the base bookmark to its tip
# (@- assumes @ is the empty change left by `jj commit`; check with `jj log`)
jj rebase -b @ -d main
jj bookmark set main -r @-

# git: from the main checkout
MAIN_ROOT=$(git -C "$(git rev-parse --git-common-dir)/.." rev-parse --show-toplevel)
cd "$MAIN_ROOT"
git checkout main && git pull && git merge <feature-branch>
```

Verify the merged result: reuse evidence only if its inputs still match, otherwise
rerun the affected gates. Then clean up the workspace (step 5) and,
in git, delete the branch with `git branch -d <feature-branch>`. Delete it
after removing the worktree, because git won't delete a branch a worktree
still has checked out.

**Push and open a PR.**

```bash
jj bookmark create <feature> -r @-  &&  jj git push -b <feature>   # jj
git push -u origin <feature-branch>                                 # git
```

Then open the PR (gh-stack for stacked PRs). See [PR descriptions and attachments](#pr-descriptions-and-attachments)
for publishing the body. Keep the workspace; the user will need it for review feedback.

**Keep.** Report the branch or bookmark and the workspace path, and leave
both alone.

**Discard.** List what will be lost (the branch or bookmark, its commits, the
workspace path) and wait for the user to confirm. Then abandon the changes
(`jj abandon 'trunk()..<feature>'`) or, in git, clean up the worktree and
force-delete the branch with `git branch -D <feature-branch>`.

## 5. Clean up the workspace

This applies only after a merge or discard. Remove a workspace only if this
workflow made it, meaning it lives under `~/.worktrees/`, a project-local
`.worktrees/` or `worktrees/`, or `~/.config/agent-skills/worktrees/`.
Anything else belongs to the harness: use its exit tool if it has one, or
leave the workspace in place.

Run removal from the main checkout, not from inside the workspace, where it
fails. In git, `MAIN_ROOT` is as in step 4; in jj, it is the default
workspace's directory (`jj workspace list` names the workspaces).

```bash
# jj
cd "$MAIN_ROOT" && jj workspace forget <name> && rm -rf "$WORKSPACE_PATH"

# git
cd "$MAIN_ROOT" && git worktree remove "$WORKTREE_PATH" && git worktree prune
```

Force-push only when the user asks for it.

## PR descriptions and attachments

For a body-only edit, go straight here; no branch or workspace changes are needed.
Keep PR-only screenshots, recordings and Markdown drafts in a temporary directory
outside the worktree (`mktemp -d`). Publish them through GitHub, not as repository
files or on a separate branch. Genuine project assets still belong in the project.

Use `gh pr create --body-file ... --attach ...` for a new PR or `gh pr edit`
for an existing one. Repeat `--attach` for each file. To place an image inline,
reference it in the draft as `![The updated sign-in screen](./after.png)`
and pass the same file to `--attach`. Paths in the draft resolve relative to
its directory. `gh` replaces the local reference with the uploaded URL and
keeps the alt text; unreferenced attachments go at the end.

For example, with `pr.md` and `after.png` in the same temporary directory:

```fish
gh pr edit 42 --repo OWNER/REPO --body-file /tmp/pr-example/pr.md \
  --attach /tmp/pr-example/after.png
```

On edits, start from the current body (`gh pr view 42 --repo OWNER/REPO --json body --jq .body`)
so `--body-file` doesn't discard existing text. If you only need to append an
image, omit `--body-file` to keep the current body. Re-read the published body
to check placement and URLs; if an upload fails, check what landed before
retrying because `gh` can publish partial results.

This needs push access and a `gh` version whose command help lists `--attach`.
If the flag isn't available, use GitHub's browser uploader rather than putting
PR media in the repo. See GitHub's [attachment docs](https://docs.github.com/en/github-cli/github-cli/attaching-files-with-github-cli#embedding-an-attachment-in-markdown).
