# Choosing a checkout

Default to the main workdir and the repository’s actual default branch or bookmark. Don’t fork, create a branch, or open a worktree just because another agent is present. Respect an explicitly requested checkout. Before switching an occupied checkout, identify its owner and what would move.

In a shared checkout, agree on files and generated outputs with the other writers; use Intercom when it’s available. Coordinate before moving HEAD, the working-copy parent or a bookmark. Inspect the actual diff just before committing: select only your paths or hunks, and leave mixed changes alone if ownership is unclear. Run final checks against the exact integrated revision. For normal integration, bring verified work onto up-to-date local main; don’t reset diverged history, merge unrelated branches, bypass review gates or push without authorization.

Isolate when requested, or when coordinating or sequencing the work would be impractical (for example, two incompatible dependency versions need the same build directory). Agree on the base and who will integrate the result back into local main. Start the separate checkout from the intended base:
`@` may contain another writer's work, and `trunk()` may be older than the
latest remote commit. Check both before choosing.

1. Check whether you are already isolated. In jj, `.jj/repo` is a file in a
   secondary workspace and a directory in the default workspace. In plain
   Git, a linked worktree has different `git rev-parse --git-dir` and
   `git rev-parse --git-common-dir` paths. Reuse an existing suitable checkout
   rather than nesting another one.
2. Prefer the harness's worktree tool if it owns workspace lifecycle. Otherwise
   use the user's chosen path, an existing ignored project worktree, or
   `~/.worktrees/<project>/<task>`. Reuse the legacy
   `~/.config/agent-skills/worktrees/` location if the project already uses it.
3. Create the workspace from the checked base, substituting the name, path, and
   revision. Use jj when `.jj/` exists; use Git only in a plain Git checkout.

   ```fish
   jj workspace add --name task --revision 'trunk()' ~/.worktrees/project/task
   # Plain Git instead:
   git worktree add -b task ~/.worktrees/project/task origin/main
   ```

4. In Pi Auto Mode, creating a linked checkout does not grant write or execute access there. Keep creation, inspection, file edits and test runs in separate calls. Use a file tool for the first write so the approval shows its target. If approval times out and blocks the task, report the action and target. Retry after explicit user authorization if still needed; permission checks still apply. The user can also review the action under `/permissions` → **Denied**.
5. Report the path and base. Verify the new checkout's status before editing.
   Use its project environment for the needed checks; don't carry failed
   baseline checks over as regressions. For integration and cleanup after the
   work is done, use `finishing-a-development-branch`.

A colocated jj repository's secondary workspace may not expose a `.git`
folder. Run jj there rather than `git checkout` or `git worktree`.
