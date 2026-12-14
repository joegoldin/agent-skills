---
name: finishing-a-development-branch
description: Finish and publish changes. Use when asked to commit and push finished work, open or merge a PR, edit its description or attach screenshots, discard a branch, or sync the primary checkouts after integration.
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
  whether HEAD is on a branch or detached. Use `git worktree list --porcelain`
  to locate the primary checkout. A detached HEAD does not establish ownership.

Identify the actual remote default (`git ls-remote --symref origin HEAD`), not
just a branch named `main`. Check whether the requested base differs.

## 3. Choose the outcome

The outcomes include a local merge, an authorized direct push, a pull request,
keeping the work as it is, or discarding it. When the user has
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
cd "$MAIN_ROOT"  # primary checkout identified in step 2
git switch "$DEFAULT" && git pull --ff-only origin "$DEFAULT" && git merge <feature-branch>
```

Verify the merged result: reuse evidence only if its inputs still match, otherwise
rerun the affected gates. Then clean up the workspace (step 5) and,
in git, delete the branch with `git branch -d <feature-branch>`. Delete it
after removing the worktree, because git won't delete a branch a worktree
still has checked out.

**Direct push.** When requested and permitted by branch protection, publish the
tested commit to the named branch. For multiple repositories, push dependencies
first; then pin their published revisions and test the consumer. A rejected
push is a reason to fetch and inspect, not to force.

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

After a merge or direct push, finish in each affected repository’s primary
checkout. Fetch and compare its default branch or bookmark with the remote
commit. In Git, fast-forward a clean default branch with `git pull --ff-only`
from its configured upstream. In jj, fetch with `jj git fetch`; check the
local default bookmark against its remote and the primary working copy’s
parent. Carry local work forward only when its contents can be preserved and
verified. Report divergence, conflicts, or a checkout in use instead of
resetting it, stashing edits, or moving somebody else’s branch.

Verify the remote commit ID, the local default’s ID, and any remaining
working changes. For an open PR, report the published head and leave its
workspace available; do not claim it has landed on the default branch.

Remove only a clean temporary workspace **this task created** after its work
has landed or the user has confirmed discard. A familiar path under
`~/.worktrees/` is not proof of ownership. Run cleanup from the primary
checkout: `git worktree remove` for Git, or `jj workspace forget` followed by
removing the verified task directory for jj. Leave pre-existing worktrees and
unrelated branches alone.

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
