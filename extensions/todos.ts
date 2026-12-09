import { constants } from "node:fs";
import { access, lstat, open, readdir } from "node:fs/promises";
import { basename, delimiter, dirname, join, resolve } from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const RECENT = "checklist-recent";
const RESTORE = "checklist-preview-restore";
const SESSION_ENV = "PI_CHECKLIST_SESSION";

function checklistSummary(content: string, fallback: string): string {
  const headers: string[] = [];
  let total = 0;
  let done = 0;
  let active = 0;
  let fence = "";
  for (const line of content.split(/\r?\n/)) {
    const marker = /^ {0,3}(`{3,}|~{3,})/.exec(line)?.[1];
    if (fence) {
      if (marker?.startsWith(fence) && /^ {0,3}(?:`+|~+)\s*$/.test(line)) fence = "";
      continue;
    }
    if (marker) { fence = marker; continue; }
    const heading = /^ {0,3}#[ \t]+(.+)$/.exec(line)?.[1]?.replace(/\s+#+\s*$/, "").trim();
    if (heading) {
      headers.push(heading);
      total = done = active = 0;
    }
    const task = /^\s*(?:[-*+]|\d+[.)])\s+\[([ xX/])\](?:\s|$)/.exec(line)?.[1];
    if (task !== undefined) {
      total++;
      if (task.toLowerCase() === "x") done++;
      if (task === "/") active++;
    }
  }
  const title = headers.at(-1) ?? fallback;
  const status = total > 0 ? `${done}/${total} done${active ? `, ${active} active` : ""}` : "No tasks";
  // The picker clips from the right: keep the current section and its progress before its history.
  const project = headers[0] && headers[0] !== title ? ` · ${headers[0]}` : "";
  return `${title} · ${status}${project}`.replace(/[\u0000-\u001f\u007f-\u009f]/g, " ");
}

async function checklists(cwd: string) {
  const pi = join(cwd, ".pi");
  const root = join(pi, "todo");
  for (const directory of [pi, root]) {
    if (!(await lstat(directory).catch((error) => {
      if (error.code !== "ENOENT") throw error;
    }))?.isDirectory()) return [];
  }
  const entries = await readdir(root, { withFileTypes: true });
  const files = await Promise.all(entries.filter((entry) => entry.isDirectory()).map(async (entry) => {
    const path = join(root, entry.name, "checklist.md");
    const stat = await lstat(path).catch((error) => {
      if (error.code !== "ENOENT") throw error;
    });
    return stat?.isFile() ? { path, modified: stat.mtimeMs } : undefined;
  }));
  return files.filter((file) => file !== undefined)
    .sort((a, b) => b.modified - a.modified || a.path.localeCompare(b.path));
}

async function checklistChoices(files: { path: string }[], active: string[], last: string | undefined) {
  const ranks = new Map(active.map((path, index) => [path, index]));
  const rank = (path: string) => {
    const live = ranks.get(path);
    if (live !== undefined) return path === last ? -1 : live;
    return path === last ? active.length : active.length + 1;
  };
  const choices = await Promise.all(files.sort((a, b) => rank(a.path) - rank(b.path)).map(async ({ path }) => {
    const slug = basename(dirname(path)).replace(/[\u0000-\u001f\u007f-\u009f]/g, " ");
    const handle = await open(path, constants.O_RDONLY | constants.O_NOFOLLOW).catch(() => undefined);
    let text = "";
    if (handle) {
      try { text = await handle.readFile("utf8"); } finally { await handle.close(); }
    }
    let tag = "";
    if (ranks.has(path)) tag = "[Open] ";
    else if (path === last) tag = "[Recent] ";
    return { path, slug, label: tag + checklistSummary(text, slug) };
  }));
  const counts = new Map<string, number>();
  for (const { label } of choices) counts.set(label, (counts.get(label) ?? 0) + 1);
  return choices.map(({ path, slug, label }) => ({ path, label: counts.get(label) === 1 ? label : `${label} · ${slug}` }));
}

async function findViewer(): Promise<string | undefined> {
  const configured = process.env.PI_CHECKLIST_VIEWER;
  const candidates = configured ? [configured] : (process.env.PATH ?? "").split(delimiter)
    .flatMap((dir) => dir ? [resolve(dir, "checklist-view")] : []);
  for (const path of candidates) {
    if (await access(path, constants.X_OK).then(() => true, () => false)) return path;
  }
}

export default function todos(pi: ExtensionAPI) {
  async function previewPaths(cwd: string, viewer: string | undefined, flag: "--active" | "--closed" | "--close-owned"): Promise<string[] | undefined> {
    if (!process.env.REX_BLOCK || !viewer) return;
    try {
      const result = await pi.exec(join(dirname(viewer), "checklist-open"), [flag], { cwd, timeout: flag === "--close-owned" ? 15000 : 6000 });
      if (result.code !== 0) return;
      const paths: unknown = JSON.parse(result.stdout);
      if (Array.isArray(paths) && paths.every(path => typeof path === "string")) return paths;
    } catch {
      // A missing viewer or unavailable Rex server must not interrupt agent work.
    }
  }

  async function openPreview(cwd: string, viewer: string, file: string) {
    const opened = await pi.exec(join(dirname(viewer), "checklist-open"), [file], { cwd, timeout: 30000 });
    if (opened.code !== 0) throw new Error(opened.stderr.trim() || "Rex could not open the checklist");
  }

  pi.on("session_start", async (event, ctx) => {
    if (ctx.mode !== "tui" || !process.env.REX_BLOCK) return;
    const session = ctx.sessionManager.getSessionId();
    // Also reaches checklist-open when the agent invokes it through Bash.
    process.env[SESSION_ENV] = session;
    if (event.reason !== "startup" && event.reason !== "resume") return;
    const entry = ctx.sessionManager.getEntries().findLast(entry => entry.type === "custom" && entry.customType === RESTORE);
    const saved = entry?.type === "custom" ? entry.data as { session?: string; paths?: unknown } | undefined : undefined;
    if (saved?.session !== session || !Array.isArray(saved.paths) || !saved.paths.length) return;
    try {
      const viewer = await findViewer();
      if (!viewer) return;
      const files = new Set((await checklists(ctx.cwd)).map(file => file.path));
      // The most recently opened preview should end up on top again.
      for (const file of [...new Set(saved.paths)].reverse()) {
        if (typeof file === "string" && files.has(file)) await openPreview(ctx.cwd, viewer, file).catch(() => undefined);
      }
    } catch {
      // Resuming Pi still works if the checkout or Rex is unavailable.
    }
  });

  pi.on("session_shutdown", async (event, ctx) => {
    if (event.reason === "reload" || ctx.mode !== "tui" || !process.env.REX_BLOCK) return;
    const session = ctx.sessionManager.getSessionId();
    if (process.env[SESSION_ENV] !== session) return;
    try {
      const viewer = await findViewer();
      const paths = await previewPaths(ctx.cwd, viewer, "--active");
      if (!paths) return;
      const previous = ctx.sessionManager.getEntries().some(entry => entry.type === "custom" && entry.customType === RESTORE);
      if (paths.length || previous) pi.appendEntry(RESTORE, { session, paths });
      if (paths.length) await previewPaths(ctx.cwd, viewer, "--close-owned");
    } finally {
      delete process.env[SESSION_ENV];
    }
  });

  async function closedPreviewNotice(ctx: ExtensionContext): Promise<string | undefined> {
    if (ctx.mode !== "tui" || !process.env.REX_BLOCK) return;
    const paths = await previewPaths(ctx.cwd, await findViewer(), "--closed");
    if (!paths?.length) return;
    const names = paths.map(path => basename(dirname(path)).replace(/[\u0000-\u001f\u007f-\u009f]/g, " "));
    ctx.ui.notify(`Checklist preview closed: ${names.join(", ")}`, "info");
    return `Checklist preview closed in Rex: ${paths.map(path => JSON.stringify(path)).join(", ")}. The Markdown still exists. Reopen only if it is useful for pending work. If it is complete and the new work is independent, start a new checklist instead.`;
  }

  pi.on("before_agent_start", async (_event, ctx) => {
    const content = await closedPreviewNotice(ctx);
    if (content) return { message: { customType: "checklist-preview-closed", content, display: false } };
  });

  pi.on("tool_result", async (event, ctx) => {
    const text = await closedPreviewNotice(ctx);
    if (text) return { content: [...event.content, { type: "text", text }] };
  });

  pi.registerCommand("todos", {
    description: "Open a worktree checklist in Rex, or /todos back to return from an owner badge",
    handler: async (args, ctx) => {
      const { cwd, ui } = ctx;
      try {
        if (args.trim() === "back") {
          const viewer = await findViewer();
          if (!process.env.REX_BLOCK || !viewer) throw new Error("Checklist return needs a Rex pane and viewer");
          const result = await pi.exec(join(dirname(viewer), "checklist-visit"), ["back"], { cwd, timeout: 10000 });
          if (result.code !== 0) throw new Error(result.stderr.trim() || "Checklist return unavailable");
          return;
        }
        const files = await checklists(cwd);
        let file = files[0]?.path;
        if (!file) {
          ui.notify("No checklists in this worktree's .pi/todo directory.", "info");
          return;
        }
        const block = process.env.REX_BLOCK;
        const viewer = await findViewer();
        const recent = ctx.sessionManager.getBranch().findLast(entry => entry.type === "custom" && entry.customType === RECENT);
        const last = recent?.type === "custom" && typeof recent.data === "string" ? recent.data : undefined;
        if (files.length > 1) {
          const active = await previewPaths(cwd, viewer, "--active");
          const choices = await checklistChoices(files, active ?? [], last);
          const selected = await ui.select("Open checklist", choices.map(choice => choice.label));
          const match = choices.find(choice => choice.label === selected);
          if (!match) return;
          file = match.path;
        }
        if (!block || !viewer) {
          ui.notify(viewer ? `Outside Rex. Run checklist-view with: ${file}` : `Checklist viewer unavailable. Open: ${file}`, "info");
          return;
        }
        await openPreview(cwd, viewer, file);
        if (file !== last) pi.appendEntry(RECENT, file);
      } catch (error) {
        ui.notify(`Could not open checklist: ${error instanceof Error ? error.message : String(error)}`, "error");
      }
    },
  });
}
