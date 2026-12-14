# Runtime and repository reference

## Launcher commands

To put all four launchers on `PATH` for one shell:

```fish
nix shell \
  github:joegoldin/agent-skills#pi \
  github:joegoldin/agent-skills#claude \
  github:joegoldin/agent-skills#agy \
  github:joegoldin/agent-skills#codex
```

Run `pi`, `claude`, `agy`, or `codex` in that shell. To pass arguments through
`nix run`, put them after `--`, for example `-- --version`. My machine's voice
setup, credentials, and host-specific rules stay in dotfiles.

The Pi launcher starts in fullscreen. Press `?` at an empty prompt for its
shortcut guide. Use `/jobs` to inspect a background job’s log, and `/result` to revisit a
saved work report. The [Pi interface guide](https://github.com/joegoldin/pi-nix/blob/master/docs/INTERFACE.md)
explains why a completed job is not necessarily a successful result.

The Claude module sets the skill listing budget, and the Codex module sets the
model, effort, approvals, and sandbox defaults. You can override these defaults
in your own module. Antigravity manages its own notifications.
See [the shared options](../modules/agent-skills.nix),
[the Pi profile](../modules/pi-profile.nix), and the
[pi-nix module declarations](https://github.com/joegoldin/pi-nix/blob/master/coding-agent/extra-options.nix) for Pi’s base options.

## How Pi invokes skills

The package manifest points Pi at `skills/`. Pi lists each automatic skill’s
name, description and file location; the model opens the matching `SKILL.md`
with `read`. It is a model choice, not a keyword rule. Use `/skill:nix-helper`
to invoke that skill explicitly. Manual-only skills such as `brainstorming`
have a command but are absent from the automatic listing.

The two [maintainer skills](../.agents/skills/) load from a trusted checkout,
not from the installed package. See [testing a skill](../.agents/skills/writing-agent-skills/testing.md)
for the offline discovery check and the live model tests.

## What's in the repo

- [`skills/`](../skills/) is the catalog. Each `SKILL.md` says when to use the
  skill and what to do. Use [avoid-ai-writing](../skills/avoid-ai-writing/SKILL.md) for house voice, prose craft, documentation structure and language checks.
- [`prompt/`](../prompt/) holds the working rules. [`plugins/`](../plugins/) holds
  separately packaged plugins such as [temporal](../plugins/temporal/README.md),
  which gives agents timestamps during a session.
- [`packages/`](../packages/) holds helper programs some skills use, including
  [`lint-prose`](../packages/vale-agent-skills/README.md). [`ATTRIBUTION.md`](../ATTRIBUTION.md)
  credits the projects this collection draws from.
