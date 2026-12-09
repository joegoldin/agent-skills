---
name: markdown-checklists
description: Track multi-step work in a local Markdown checklist and optionally preview it live in Rex. Use when work has several independently verifiable milestones, or when asked to create, resume, share, or show a todo checklist.
---

# Markdown checklists

The Markdown file is the tracker. No Pi session state or Rex pane is required to read or edit it.

## Reuse the checklist

For read-only work, track milestones in the conversation unless the user asks for a file. Otherwise, look for the checklist already open for this work. Update its tasks while the goal is unchanged. For a new phase or a follow-on goal, append a new `# Title` below the earlier list in the same file. Leave old tasks and their actual states intact; older sections start collapsed. Use `##` subheadings sparingly, for groups worth expanding independently; a few related steps usually need only indentation.

Start a separate `.pi/todo/<topic>.<unique-suffix>/checklist.md` only for genuinely independent work, a different worktree, or a checklist that needs its own writer or handoff. Use the worktree you're actually working in, not another checkout or your home directory. If there's no suitable writable directory or `.pi` or `.pi/todo` is a symlink, track progress in the conversation instead.

From the active checkout or working directory, in fish:

```fish
set -l root "$PWD/.pi/todo"
test ! -L "$PWD/.pi"; and test ! -L "$root"; and mkdir -p -- "$root"; and mktemp -d "$root/topic.XXXXXXXX"
```

Write `checklist.md` in the printed directory and share its absolute path in the conversation or handoff. Keep scratch checklists out of commits unless the user asks to include one.

## Keep the list scannable

Use the same compact format in chat and in files: a short title and one line per independently verifiable milestone. Use a verb and an outcome; leave routine substeps, commands, logs, and rationale in supporting docs. When a row needs more context, link a short label to existing documentation or a sibling note. In a Markdown file, make local links relative to `checklist.md`; in chat, use a workspace-relative path when the client supports it.

```markdown
# Upgrade staging

- [/] #aa Upgrade staging
  - [x] #ab Smoke-test the repair
  - [/] #ac Deploy after #ab ([runbook](../../../docs/staging-upgrade.md))
    - [ ] #ad Verify the deployed version
- [ ] #ae Promote after #ad
```

Give each task a stable lowercase ID immediately after the checkbox. For new files start at `#aa`, then `#ab` … `#az`, `#ba`; keep existing IDs (including `#a` … `#z`) on edits and moves. Use the next unused ID anywhere in the file, including its folded history. Indent children by two spaces per level, up to two levels below the root. Refer to earlier or later items by ID, not position. Enter follows the first task reference on the selected line.

Read the current file before updating it. A checklist is task scratch, not a permission record or audit log. Use `[ ]` for pending work, `[/]` for work in progress, and `[x]` only when evidence confirms completion. Keep the `[/]` marker even in renderers that display it as plain text. For a blocked item, give the blocker or next action in a short phrase and link details if needed. On resume, reconcile the same file with current results. A checked box records progress; it does not execute anything or waive a gate.

For shared work, give agents the same absolute path and distinct items. Keep one writer (the coordinator by default); peers send evidence for their items rather than racing to rewrite the file. If agents cannot access the same filesystem, exchange updates and let the coordinator edit. A checklist does not authorize delegation or network sync.

For an assigned task, optionally append `<!-- pi-owner: id=FULL_INTERCOM_ID name=routing rex-block=block:UUID -->` to its checkbox line. Get the exact ID and last-known pane from the live Intercom roster; use a short human-readable label (letters, numbers, dots, underscores or hyphens). Do not invent an owner or tag routine solo work. Click `π – routing` or select the task and press Tab then Enter. `/todos back` in the visited Pi pane returns to that checklist. An offline or unverifiable owner is not a reason to open another pane.

Keep coordination in Intercom and refer to task IDs. Put a lasting caveat beneath its task. When a decision spans tasks, append `## Handoff notes` with one Markdown bullet per decision; it starts folded. Omit empty sections and chat transcripts.

## Finish a checklist in Pi

Before publishing a Result, check whether a pending build or test can change what you mark `[x]` or claim is verified. For those jobs in the current interactive request, finish any independent work first, then call `work_result_wait` with their task IDs. Yield without a final reply. When Pi wakes you, use the outcomes to update the checklist and write one Result. For example, if the picker works but the same checklist still needs a system build, wait for the build rather than publishing “build still running” as the Result.

Leave unrelated jobs and detached services out of the checkpoint. In `/goal` mode use the goal workflow instead. If Pi releases the wait because the user chose **Show result now** or the deadline expired, give an interim report and name the rows still awaiting evidence.

## Show the live checklist in Rex

In Pi, `/todos` opens a checklist from the current worktree beside your pane
without moving focus. With several checklists, the picker shows headings and
progress. It preselects the live preview from this pane when available, then
the last checklist opened in this conversation, then the newest file. Outside
Rex, the command shows the selected file's path.

Quitting Pi closes its checklist previews. Resuming the conversation reopens
only the checklists that were still open, using the current pane for placement.
A preview with a foreground editor is left open to protect unsaved edits.

When you create or resume a checklist in Rex, preview it unless the user opts out. Run `checklist-open /absolute/path/to/checklist.md` from the calling pane (or use the `checklist-open` beside `PI_CHECKLIST_VIEWER`). The preview floats at the top right of that pane, even for long lists. If the pane is too small for a float, the preview takes the smaller side of a split. Neither placement takes focus or moves other previews.

Save the returned viewer block ID and capture it once to check rendering. Ctrl-D or the Rex close button closes the preview, not the file. Pi reports the closure on its next prompt or tool result. If visibility is uncertain, use `checklist-open --active` from the owning Pi pane. Reopen an unfinished checklist if its preview would help with ongoing work; leave a completed one closed and start a new checklist for independent work.

If a new file *replaces* the checklist for this task, open and verify the new preview first. Then inspect the recorded old pane and quit it with Ctrl-D only if it is still this task’s old viewer in preview mode. Leave it alone if it is editing, has an unsaved draft, belongs to another task, or its identity is uncertain.

Space cycles a task. On a heading, Space, Enter, or clicking its triangle folds or unfolds it. Ctrl-E opens nano. Ctrl-A adds a checkbox; type `# Title` instead to append a checklist, or `## Title` for a subgroup. No separate section shortcut is needed. The preview reloads external saves, including atomic replacements. If another writer changed the file while you edited, saving keeps your version in a private `.todo-draft-*` file beside the checklist and shows its name. Save edits before handing the checklist to another writer. Without Rex, share the path or run `checklist-view` in a terminal; if it isn't installed, open the plain Markdown.
