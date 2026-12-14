# Attribution

## Superpowers Skills

The following skills are derived from [obra/superpowers](https://github.com/obra/superpowers)
(vendored at upstream **v6.1.1**), licensed under the MIT License:

- brainstorming
- finishing-a-development-branch
- subagent-driven-development (including the reviewer brief from requesting-code-review)
- systematic-debugging
- test-driven-development
- writing-skills

These skills are adapted from their originals. The workflows (red-green-refactor,
root-cause debugging, plan execution through subagents with per-task review,
brainstorming into a design) are upstream's; the text has been rewritten for
current models:

- **Rewritten as guidance.** Iron laws, rationalization tables, red-flag lists,
  shouted imperatives, "announce at start" lines, and pressure-test fixtures are
  removed; each skill states its method, what done means, and when to involve
  the user. Descriptions say what the skill does and a narrow when. The
  `skill-style` flake check holds these rules.
- **Removed.** `executing-plans` (subagent-driven-development covers running a
  plan without subagents) and `verification-before-completion` (the reporting
  rules in `prompt/shared` cover it). writing-skills drops upstream's
  persuasion-principles, the vendored Anthropic best-practices copy and the
  graphviz helpers, and replaces testing-skills-with-subagents with a shorter
  `testing.md`.
- **jj-aware.** `finishing-a-development-branch` uses jj workspaces and
  bookmarks where a repository has `.jj/`.
- **Genericization** — the `Superpowers` project name and its filesystem
  conventions are renamed for this plugin: cross-skill references drop the
  `superpowers:` namespace prefix, `~/.config/superpowers/` → `~/.config/agent-skills/`,
  `.superpowers/brainstorm/` → `.agent-skills/brainstorm/`, `docs/superpowers/{plans,specs}/`
  → `docs/plans/`, `using-superpowers` → `using-agent-skills`, and visible
  "Superpowers" UI branding is dropped.
- **Worktree conventions.** The former `using-git-worktrees` guidance from
  Superpowers now lives in `jujutsu`’s workspace reference. It and
  `finishing-a-development-branch` use `~/.worktrees/$project/$BRANCH_NAME`
  and recognize the legacy `~/.config/agent-skills/worktrees/` path.
- **`brainstorming` visual companion** — `scripts/server.cjs` `brandMarkup()` is
  neutralized to render nothing, which drops the Superpowers brand footer and
  avoids the remote `primeradiant.com` brand-image request (a version-tagged
  beacon) so the companion never phones home.

See the superpowers repository for the original versions.

## Other Skills

- **watching-videos** — pairs with the `watchyt` CLI in
  [joegoldin/dotfiles](https://github.com/joegoldin/dotfiles), which is a
  customized port of [bradautomates/claude-video](https://github.com/bradautomates/claude-video)
  (MIT License). The skill itself is original; the CLI it drives is the port.

- **pixeldrain** — pairs with the `pxd` CLI in `packages/pxd/` (original to this
  repo). The skill prose and the CLI are both original; only the underlying
  pixeldrain.com HTTP API is third-party. API documentation:
  https://pixeldrain.com/api

- **gh-stack** — synthesized from the official agent skill and documentation
  shipped in [github/gh-stack](https://github.com/github/gh-stack) (MIT License),
  at upstream **v0.1.0**. Upstream's `skills/gh-stack/` (`SKILL.md`,
  `references/{commands,stack-design,troubleshooting}.md`) and its docs site
  (`docs/src/content/docs/reference/{rest,merge,graphql,webhooks}-api.md`) were
  merged and restructured rather than vendored: upstream's three reference files
  are consolidated into `references/cli.md`, and `references/api.md` — covering
  the REST `/stacks` endpoints, the async merge API, GraphQL, and webhooks — is
  written from the upstream API docs, which upstream's skill does not cover.
  Frontmatter lives in `skill.nix` per this repo's convention, and the
  description is rewritten as triggering conditions only. Factual details
  (the `view --json` schema, exit codes 0–10) were verified against the v0.1.0
  Go source rather than the prose, which is incomplete on both.

## Vibe Modeling Skill

The `vibe-modeling` skill methodology is distilled from
[cjtrowbridge/vibe-modeling](https://github.com/cjtrowbridge/vibe-modeling).
Upstream does not declare a license; this attribution is offered as a courtesy.
The skill prose is original; the `vibecad` CLI in `packages/vibecad/` is original
to this repo and adapts the upstream's design ideas (numbered revisions,
parameter JSON files, multi-view rendering) without copying upstream code.

## Avoid AI Writing Skill + Detector

The editorial catalog in `skills/avoid-ai-writing/` was adapted from [conorbronsdon/avoid-ai-writing](https://github.com/conorbronsdon/avoid-ai-writing) v3.10.0. The `lint-prose` package now uses the detector, house mechanics and generated Vale styles from [v3.41.0](https://github.com/conorbronsdon/avoid-ai-writing/releases/tag/v3.41.0). Both the CLI and web upload ship the upstream MIT license (Copyright © 2026 Conor Bronsdon).

Both distributions include [commonmark.js 0.31.2](https://github.com/commonmark/commonmark.js), copyright John MacFarlane. The bundled parser identifies quoted and coded blocks by their source lines. Its BSD-2-Clause license and accompanying notices ship as `LICENSE.commonmark`.

Upstream credits its own pattern research to Pangram Labs, Wikipedia's "Signs of
AI writing," [blader/humanizer](https://github.com/blader/humanizer),
[brandonwise/humanizer](https://github.com/brandonwise/humanizer),
[Aboudjem/humanizer-skill](https://github.com/Aboudjem/humanizer-skill), and the
OpenClaw humanizer ecosystem. These are upstream’s research credits.

## Prose Craft Skill

The `avoid-ai-writing/references/prose-craft.md` guide teaches generative writing techniques and keeps the
coined terminology (freighting, telescoping, melted-together words, line-ups,
recyclables with its simile-reforming / antiquing / soldering / culturing moves,
netting, and hieroglyphics) from Gary and Glynis Hoffman's *Adios, Strunk and
White: A Handbook for the New Academic Essay*.

Copyright protects expression, not methods or ideas (17 USC 102(b)). This skill
reproduces none of the book: every line of prose and every example in the craft reference
is original to this repo. The book is credited here as the source of the
techniques and their names. No part of *Adios, Strunk and White*, or any summary
of it, is included.

## temporal hook

The `agent-skills-temporal` plugin vendors `temporal.py` from
[asakin's gist](https://gist.github.com/asakin/e4225721bb8f16dd6bc34f4eec5499f9)
(v1). A v2 with extended features lives at
https://github.com/asakin/claude-context-hook.

Vendored with minor modifications:

- `$TEMPORAL_STATE_DIR` env var honored (defaults preserved) so each CLI gets
  a distinct state directory.
- `SessionStart` fires on startup/resume in addition to compact, to support
  non-Claude CLIs that may not pass a `source` field.
- Defensive `OSError` / `JSONDecodeError` handling around state I/O.

See `plugins/temporal/README.md` for the diff narrative. The gist's license
is not explicitly declared (GitHub gist default); we credit upstream by
linkback as a courtesy.

## Reverse Engineering Skill + re-shell devShell

The `reverse-engineering` skill (including its `references/` for Android,
Windows, web, and hardware targets, formerly the separate `android-re`,
`windows-re`, and `web-re` skills), and the `devShells.<linux>.re-shell`
output in `flake.nix`, are derived from
[schlarpc/re-shell](https://github.com/schlarpc/re-shell) and the accompanying
write-up
[*Everything I own, owned*](https://schlarp.com/posts/everything-i-own-owned/).

**No upstream license.** re-shell declares no license (no `LICENSE` file, GitHub
reports no SPDX id), so its prose is all-rights-reserved and is not vendored.
Following the same courtesy-credit approach this repo uses for `vibe-modeling`
and `prose-craft`: the skills port the *facts* — tool names, invocations,
command tables, workflow steps, and technical gotchas, which are uncopyrightable
methods and facts under 17 USC 102(b) — and the prose in `SKILL.md` and its references is
original to this repo. No `SKILL.md` or `CLAUDE.md` text from re-shell is copied.

**devShell.** The `re-shell` devShell adapts upstream's `flake.nix`: the same
uv2nix + pyproject-nix + pyproject-build-systems machinery, the same package
set, the same environment variables and `wordlists` linkFarm, and the
`pyproject.toml` / `uv.lock` / `package.json` / `package-lock.json` workspace
files (upstream's lockfiles, which pin a known-building dependency closure).
Local changes: it is scoped to `x86_64-linux` (the toolchain is x86_64-centric —
some tools have no aarch64 build — and this keeps Darwin and aarch64 evaluation
of the plugin outputs intact); Python is pinned to 3.13 because `uv.lock`'s
wheels stop at cp313; it is entered through the `re-shell` launcher
(`packages/re-shell`), which on macOS boots the shell in a vfkit microVM built
by `lib/re-vm.nix` — original code, using
[microvm.nix](https://github.com/microvm-nix/microvm.nix) (MIT) as a flake
input, with no upstream equivalent; it is exposed as an opt-in
`nix develop .#re-shell` rather than bundled into the plugin buildEnv; upstream's
`treefmt`/`systems` inputs and the in-shell formatter are dropped; and it uses
this repo's `config.allowUnfree = true` instead of upstream's per-package
`allowUnfreePredicate`. Upstream's own exclusions are carried over with their
reasons: `androguard` (broken `dataset` dep in nixpkgs) and `blackboxprotobuf`
(hard-pins `protobuf==3.10.0`).

## kicad Skill

The analysis, simulation, and JLCPCB material in the `kicad` skill is vendored
from [aklofas/kicad-happy](https://github.com/aklofas/kicad-happy) (MIT
License, Copyright (c) 2025 Andrew Klofas), at upstream commit
`a6bba1add1e18b89e3aa0824b9769ed1d9d79174`. The upstream `LICENSE` is
preserved at `skills/kicad/LICENSE`.

Three of upstream's eleven skills are taken, plus one script from a fourth:

- `skills/kicad/{references,scripts,review}` → `kicad-happy/kicad/`, with
  upstream's `SKILL.md` as `kicad-happy/kicad/guide.md`
- `skills/spice/{references,scripts}` → `kicad-happy/spice/`, with its
  `SKILL.md` as `kicad-happy/spice/guide.md`
- `skills/jlcpcb/SKILL.md` → `references/jlcpcb.md`
- `skills/bom/scripts/translate_bom_pnp.py` → `kicad-happy/bom/scripts/`

The `kicad-happy/<skill>/` layout keeps upstream's sibling-relative imports
(`spice` loads `../../kicad/scripts`) working unchanged. Local changes:

- The three vendored `SKILL.md` files lose their YAML frontmatter, so no
  runtime mistakes them for separate skills. Their bodies are unchanged.
- `kicad/scripts/gen_output_schema_md.py` is dropped: it is a maintainer tool
  that regenerates `output-schema.md` and imports the unvendored `emc` skill.
- The `SKILL.md` is original to this repo. It routes design changes through the
  Konnect MCP tools and maps upstream's paths onto this layout.
- Upstream's `bom`, `datasheets`, `digikey`, `element14`, `emc`, `lcsc`,
  `mouser`, and `pcbway` skills are not vendored. The analyzers' optional
  `datasheets` imports fall back cleanly without it.

This skill replaces the `tscircuit` skill, which was vendored from
[tscircuit/skill](https://github.com/tscircuit/skill) (MIT) and has been
removed.

## Simple English reference

The `avoid-ai-writing/references/simple-english.md` guide is a synthesis of
[AminBlg/SimpleEnglish](https://github.com/AminBlg/SimpleEnglish) (MIT License,
Copyright (c) 2026 AminBlg), which paraphrases ASD-STE100 Issue 9 as an agent
skill. This repo's version keeps upstream's rule catalog, mode split, modal
ladder, and worked example; it replaces upstream's by-hand mechanical checklist
with the `SimpleEnglish` Vale style, rewrites the reference material, and adds
the profile mapping. Upstream's `prompts/` and `evals/` are not vendored.

ASD-STE100 itself is not reproduced. Both upstream and this skill paraphrase the
rules and omit the copyrighted dictionary. ASD-STE100 is a registered trademark
of ASD; the standard is a free download at asd-ste100.org. Neither upstream nor
this repo is affiliated with or endorsed by ASD or STEMG.

## Diátaxis reference

The `avoid-ai-writing/references/diataxis.md` guide adapts [Diátaxis](https://diataxis.fr) by Daniele Procida,
published under **CC BY-SA 4.0**
([source](https://github.com/evildmp/diataxis-documentation-framework)).

`skills/avoid-ai-writing/references/{diataxis,mode-checklists}.md` is adapted material: the map, the compass, the four modes and
their principles, the language patterns, the workflow loop, and the functional /
deep quality distinction all come from diataxis.fr. The wording is largely
rewritten and the checklists, split recipes, and Vale rules are original, but the
framework and its structure are Procida's.

**`skills/avoid-ai-writing/references/{diataxis,mode-checklists}.md` and `packages/vale-agent-skills/styles/Diataxis/` are
therefore licensed CC BY-SA 4.0**, and anyone redistributing them must keep that
license and this attribution.


The Vale profiles and fixtures come from PR #6. `lint-prose` uses unmodified [Vale](https://github.com/vale-cli/vale) (MIT).
