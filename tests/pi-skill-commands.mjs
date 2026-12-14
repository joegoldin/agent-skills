import assert from "node:assert/strict";
import { readFileSync, mkdtempSync, symlinkSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const [modules, plugin] = process.argv.slice(2);
const load = name => import(pathToFileURL(`${modules}/@earendil-works/pi-coding-agent/dist/${name}.js`).href);
const { formatSkillsForPrompt, loadSkills } = await load("core/skills");
const { AgentSession } = await load("core/agent-session");
const { InteractiveMode } = await load("modes/interactive/interactive-mode");
const manifest = JSON.parse(readFileSync(join(plugin, "package.json"), "utf8"));
assert.deepEqual(manifest.pi.prompts ?? [], [], "skills must not also be registered as prompt templates");
const dir = mkdtempSync(join(tmpdir(), "pi-skill-registration-"));
try {
  symlinkSync(join(plugin, "skills"), join(dir, "skills"), "dir");
  const loaded = loadSkills({ cwd: dir, agentDir: dir, skillPaths: [join(plugin, "skills")], includeDefaults: true });
  assert.equal(loaded.diagnostics.length, 0, "global and package paths must resolve to the same skills without collisions");
  assert(loaded.skills.length > 0);
  const advertised = formatSkillsForPrompt(loaded.skills);
  assert(!advertised.includes("<name>brainstorming</name>"), "manual-only skills must stay out of the automatic listing");
  assert(advertised.includes("<name>nix-helper</name>"));
  assert(!advertised.includes("This is an opt-in design conversation"), "full instructions should only load on demand");
  const loader = { getSkills: () => loaded };
  let core;
  const runner = { getRegisteredCommands: () => [], bindCore: value => { core = value; } };
  const session = { _resourceLoader: loader, resourceLoader: loader, extensionRunner: runner, promptTemplates: [] };
  AgentSession.prototype._bindExtensionCore.call(session, runner);
  const commands = core.getCommands();
  assert.equal(commands.length, loaded.skills.length);
  assert.equal(new Set(commands.map(command => command.name)).size, commands.length);
  assert(commands.every(command => command.name.startsWith("skill:")), "use Pi's existing namespaced registration only");
  assert.equal(commands.filter(c => c.name === "skill:brainstorming").length, 1);
  const expanded = AgentSession.prototype._expandSkillCommand.call(session, "/skill:brainstorming Compare two designs");
  assert(expanded.startsWith('<skill name="brainstorming"'));
  assert(expanded.includes("This is an opt-in design conversation"));
  assert(expanded.endsWith("Compare two designs"));
  const host = { session, settingsManager: { getEnableSkillCommands: () => true, getRemoteControlEnabled: () => false }, sessionManager: { getCwd: () => dir }, skillCommands: new Map(), prefixAutocompleteDescription: value => value };
  const provider = InteractiveMode.prototype.createBaseAutocompleteProvider.call(host);
  const names = (await provider.getSuggestions(["/brainstorm"], 0, 11, { signal: new AbortController().signal })).items.map(item => item.value);
  assert(names.includes("skill:brainstorming"));
  assert(!names.includes("brainstorming"));
  for (const name of ["obsidian-cli", "zmx", "writing-skills", "using-garnix-ci", "dotfiles-update", "pixeldrain", "agent-skills-nix-config", "writing-agent-skills", "nix-dotfiles"]) {
    assert(!commands.some(c => c.name === `skill:${name}`), `${name} must not be installed globally`);
  }
  assert.equal(names.length, new Set(names).size);
  console.log(`${commands.length} skills registered once through native /skill:NAME commands; no short aliases`);
} finally { rmSync(dir, { recursive: true, force: true }); }
