# agent-skills

I keep my agent workflows here so I can switch between Claude Code, Antigravity
CLI, Codex, and Pi without teaching each one how I work. The same instructions
for handling a GitHub review thread, keeping a checklist in Rex, or editing a
paragraph are packaged in each agent's format.

## Run my agent setup

From the project you want to work in, run one of these commands:

```fish
nix run github:joegoldin/agent-skills#pi
nix run github:joegoldin/agent-skills#claude
nix run github:joegoldin/agent-skills#agy
nix run github:joegoldin/agent-skills#codex
```

You need Nix with `nix-command` and `flakes` enabled, but not Home Manager.
The launchers use the shared profiles below: Pi, Claude Code, Antigravity CLI,
and Codex keep their usual config directories, logins, and sessions. Profile
settings win for keys they manage. Sign in through the agent if you haven't
used it before. In Pi, use `/login`.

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

## Install the skills with Home Manager

Add this input to your flake and pass `inputs` to your Home Manager modules
via `extraSpecialArgs = { inherit inputs; };`:

```nix
inputs.agent-skills.url = "github:joegoldin/agent-skills";
```

This module configures all four agents. For one agent, keep its import and
matching `programs` option. Keep `agent-skills` for the shared configuration.

```nix
{ inputs, ... }:
{
  imports = with inputs.agent-skills.homeManagerModules; [
    agent-skills
    claude
    antigravity
    codex
    pi
  ];

  programs = {
    claude-nix.enable = true;
    antigravity-cli-nix.enable = true;
    codex-nix.enable = true;
    pi.coding-agent.enable = true;
  };
}
```

Rebuild your Home Manager configuration, then launch the agents by name. This
flake supports x86-64 and ARM64 Linux and Apple Silicon macOS.

The shared module manages `~/.agents/skills`, puts the commands skills rely on
(such as `re-shell`, `figr` and `pxd`) on your PATH, and translates
`programs.agent-skills.mcpServers` into each configured agent's format. It also
applies the shared working rules: Claude Code, Antigravity, and Codex keep their
built-in prompts, while Pi gets a full replacement prompt. It also sets the
[auto-mode rules](modules/auto-mode-policy.nix) that Claude Code and Pi's
classifiers follow; your own `programs.agent-skills.autoMode` entries add to
them.

The Pi launcher starts in fullscreen. Press `?` at an empty prompt for its
shortcut guide. Use `/todos` to open the worktree checklist in Rex, `/jobs`
to inspect a background job’s log, and `/result` to revisit a saved work
report. The [Pi interface guide](https://github.com/joegoldin/pi-nix/blob/master/docs/INTERFACE.md)
explains why a completed job is not necessarily a successful result.

The Claude module sets the skill listing budget, and the Codex module sets the
model, effort, approvals, and sandbox defaults. You can override these defaults
in your own module. Antigravity manages its own notifications.
See [the shared options](modules/agent-skills.nix),
[the Pi profile](modules/pi-profile.nix), and the
[pi-nix README](https://github.com/joegoldin/pi-nix#readme) for Pi's base options.

## Build a bundle

The CLI bundles are `claude-plugin`, `antigravity-plugin`, `codex-plugin`, and
`pi-plugin`. A build gives you a directory, not an installed plugin:

```fish
nix build github:joegoldin/agent-skills#claude-plugin
```

For Claude on the web or desktop, build the upload bundle instead:

```fish
nix build github:joegoldin/agent-skills#web-skills-zips
```

Upload the zip you want from `result/` under **Customize → Skills**. Each zip
contains one skill. Some skills rely on local tools and are meant for the CLI.

## What's in the repo

- [`skills/`](skills/) is the catalog. Each `SKILL.md` says when to use the
  skill and what to do. Start with [prose-craft](skills/prose-craft/SKILL.md)
  to tighten a draft, then use [avoid-ai-writing](skills/avoid-ai-writing/SKILL.md)
  to cut boilerplate without losing the author's voice.
- [`prompt/`](prompt/) holds the working rules. [`plugins/`](plugins/) holds
  separately packaged plugins such as [temporal](plugins/temporal/README.md),
  which gives agents timestamps during a session.
- [`packages/`](packages/) holds helper programs some skills use, including
  `avoid-ai-detect` and `checklist-view`. [`ATTRIBUTION.md`](ATTRIBUTION.md)
  credits the projects this collection draws from.
