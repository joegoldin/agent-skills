import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const { default: todos } = await import(pathToFileURL(process.argv[2]).href);
const cwd = mkdtempSync(join(tmpdir(), "pi-todos-"));
const root = join(cwd, ".pi/todo");
const block = "block:01a21059-3f19-7c0c-a37e-881042bcb88a";
const viewer = join(cwd, "viewer");
const older = join(root, "older checklist", "checklist.md");
let entries = [];
const calls = [];
const notices = [];
const hooks = new Map();
let closed = [];
let command;
let active = [];
let selectedIndex;
let session = "test-conversation";
const context = { cwd, mode: "tui", ui: { notify: (text, type) => notices.push([text, type]) }, sessionManager: {
  getSessionId: () => session,
  getEntries: () => entries,
  getBranch: () => entries,
} };
let choices;
let splitCode = 0;
todos({
  registerCommand(name, value) { assert.equal(name, "todos"); command = value; },
  on(name, hook) { hooks.set(name, hook); },
  appendEntry(customType, data) { entries.push({ type: "custom", customType, data }); },
  async exec(program, args, options) {
    if (args[0] === "--active") return { code: 0, stdout: JSON.stringify(active) };
    calls.push({ program, args, options });
    if (args[0] === "--closed") return { code: splitCode, stdout: JSON.stringify(closed.splice(0)) };
    if (args[0] === "--close-owned") {
      assert.equal(process.env.PI_CHECKLIST_SESSION, session);
      assert.deepEqual(entries.at(-1), { type: "custom", customType: "checklist-preview-restore", data: { session, paths: active } });
      active = [];
      return { code: 0, stdout: "[]" };
    }
    return { code: splitCode, stderr: "split error" };
  },
});
const run = (args = "") => command.handler(args, { cwd, sessionManager: { getBranch: () => entries }, ui: {
  notify: (message, type) => notices.push([message, type]),
  select: (_, items) => { choices = items; return items[selectedIndex]; },
} });
try {
  process.env.REX_BLOCK = block;
  process.env.PI_CHECKLIST_VIEWER = viewer;
  writeFileSync(viewer, "#!/bin/sh\n", { mode: 0o700 });
  await run();
  assert.match(notices.pop()[0], /No checklists/);
  assert.equal(calls.length, 0);

  for (const [name, time] of [["older checklist", 1], ["newer checklist", 2]]) {
    const dir = join(root, name);
    mkdirSync(dir, { recursive: true });
    const file = join(dir, "checklist.md");
    writeFileSync(file, name.startsWith("older")
      ? "# Gram integration\n- [x] Original task\n# Cursor placement\n- [x] Reproduce\n- [/] Test\n- [ ] Finish\n```md\n# Not a section\n- [ ] Example\n```\n"
      : "# Desktop rollout\n- [X] Test\n");
    utimesSync(file, time, time);
  }
  symlinkSync(join(root, "older checklist"), join(root, "ignored"));
  await run();
  const olderLabel = "Cursor placement · 1/3 done, 1 active · Gram integration";
  assert.deepEqual(choices, ["Desktop rollout · 1/1 done", olderLabel]);
  assert.equal(calls.length, 0, "cancelling selection must not open a pane");
  assert.deepEqual(entries, []);

  active = [older];
  await run();
  assert.equal(choices[0], `[Open] ${olderLabel}`, "an existing float is the default before the first /todos selection");
  active = [];
  selectedIndex = 1;
  await run();
  assert.equal(calls.length, 1);
  assert.deepEqual(calls[0], {program: join(cwd, "checklist-open"), args: [older],options:{cwd,timeout:30000}});
  assert.equal(notices.length, 0);
  assert.deepEqual(entries, [{ type: "custom", customType: "checklist-recent", data: older }]);

  selectedIndex = undefined;
  await run();
  assert.equal(choices[0], `[Recent] ${olderLabel}`);
  active = [join(root, "newer checklist", "checklist.md")];
  await run();
  assert.equal(choices[0], "[Open] Desktop rollout · 1/1 done", "a live preview takes priority over a closed checklist");
  active = [];
  const previousConversation = entries;
  entries = [];
  await run();
  assert.equal(choices[0], "Desktop rollout · 1/1 done", "a different conversation does not inherit the last choice");
  entries = previousConversation;
  selectedIndex = 0;

  await run("back");
  assert.deepEqual(calls.at(-1), {program: join(cwd, "checklist-visit"), args: ["back"], options:{cwd,timeout:10000}});
  splitCode = 1;
  await run();
  assert.deepEqual(notices.pop(), ["Could not open checklist: split error", "error"]);

  const beforeStart = hooks.get("before_agent_start");
  const toolResult = hooks.get("tool_result");
  const content = [{ type: "text", text: "original" }];
  splitCode = 0;
  closed.push(older);
  const notice = (await beforeStart({}, context)).message;
  assert.deepEqual(notices.pop(), ["Checklist preview closed: older checklist", "info"]);
  assert.equal(notice.customType, "checklist-preview-closed");
  assert.match(notice.content, /Checklist preview closed in Rex/);
  assert.ok(notice.content.includes(older));
  assert.equal(await beforeStart({}, context), undefined, "no repeated notification");
  assert.equal(notices.length, 0);
  closed.push(older);
  const result = await toolResult({ content }, context);
  assert.deepEqual(notices.pop(), ["Checklist preview closed: older checklist", "info"]);
  assert.deepEqual(result.content, [...content, { type: "text", text: notice.content }]);
  splitCode = 1;
  assert.equal(await toolResult({ content }, context), undefined, "Rex failure is not a closure");
  assert.equal(notices.length, 0);

  delete process.env.REX_BLOCK;
  calls.length = 0;
  assert.equal(await beforeStart({}, context), undefined);
  await run();
  assert.equal(calls.length, 0);
  assert.match(notices.pop()[0], /Outside Rex/);

  process.env.REX_BLOCK = block;
  process.env.PI_CHECKLIST_VIEWER = join(cwd, "missing");
  await run();
  assert.equal(calls.length, 0);
  assert.match(notices.pop()[0], /viewer unavailable/);

  process.env.PI_CHECKLIST_VIEWER = viewer;
  const started = hooks.get("session_start");
  const shutdown = hooks.get("session_shutdown");
  await started({ reason: "startup" }, context);
  assert.equal(process.env.PI_CHECKLIST_SESSION, session);
  assert.equal(calls.length, 0, "a new conversation does not open a preview");
  const newer = join(root, "newer checklist", "checklist.md");
  active = [older, newer];
  await shutdown({ reason: "reload" }, context);
  assert.equal(calls.length, 0, "reload does not close live previews");
  await shutdown({ reason: "quit" }, context);
  assert.deepEqual(calls.splice(0).map(call => call.args), [["--close-owned"]]);
  assert.equal(process.env.PI_CHECKLIST_SESSION, undefined);
  const saved = entries.at(-1);
  saved.data.paths.push(join(cwd, "outside.md"), join(root, "ignored", "checklist.md"));

  session = "different-conversation";
  await started({ reason: "startup" }, context);
  assert.equal(calls.length, 0, "a fork cannot inherit another conversation's previews");
  session = "test-conversation";
  await started({ reason: "startup" }, context);
  assert.deepEqual(calls.splice(0).map(call => call.args), [[newer], [older]], "CLI resume restores only existing worktree checklists, newest on top");
  await shutdown({ reason: "quit" }, context);
  assert.deepEqual(entries.at(-1).data.paths, [], "manually closed previews are not restored");
  await started({ reason: "resume" }, context);
  assert.equal(calls.length, 0);
} finally {
  delete process.env.PI_CHECKLIST_SESSION;
  rmSync(cwd, { force: true, recursive: true });
}
console.log("PASS: /todos discovers, selects and safely opens worktree checklists");
