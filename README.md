# agent-skills

I keep my agent workflows here so I can switch between Claude Code, Antigravity
CLI, Codex, and Pi without teaching each one how I work. The same instructions
for handling a GitHub review thread, keeping a checklist in Rex, or editing a
paragraph are packaged in each agent's format.

## Run my Pi setup

From the project you want to work in, run:

```fish
nix run github:joegoldin/agent-skills#pi
```

You need Nix with `nix-command` and `flakes` enabled, but not Home Manager.
This runs the same shared Pi profile as the Home Manager module: the prompt,
skills, extensions, model defaults, fullscreen UI, and auto mode. It uses Pi's
normal `~/.pi/agent` directory, so you keep your existing logins and sessions.
The profile's settings take precedence for keys it manages. If you're new to
Pi, use `/login` to sign in. My machine's voice setup, credentials, and
host-specific rules stay in dotfiles.

## Run the base CLIs

Use these commands if you just want the binaries without this repo's profiles.
For the configured Claude Code, Antigravity CLI, or Codex setup, use [Home
Manager](#install-the-skills-with-home-manager).

```fish
# Claude Code
nix run --accept-flake-config github:numtide/llm-agents.nix#claude-code

# Antigravity CLI
nix run --accept-flake-config github:numtide/llm-agents.nix#antigravity-cli

# Codex
nix run --accept-flake-config github:numtide/llm-agents.nix#codex

# Pi (Bun build, also used by the Home Manager profile)
nix run --accept-flake-config github:joegoldin/pi-nix#coding-agent-bun
```

`--accept-flake-config` accepts the flake's Nix settings, including any binary
caches it declares. Omit it if you want Nix to ask first. To pass CLI arguments,
put them after `--`, for example `-- --version`.

To put all four on `PATH` in a temporary shell:

```fish
nix shell --accept-flake-config \
  github:numtide/llm-agents.nix#claude-code \
  github:numtide/llm-agents.nix#antigravity-cli \
  github:numtide/llm-agents.nix#codex \
  github:joegoldin/pi-nix#coding-agent-bun
```

Run `claude`, `agy`, `codex`, or `pi` in that shell. These commands use the
agents' usual local configuration. They don't install this repository's skill
bundles or apply its settings. The default `agent-skills` output is still a
Claude plugin directory; use `#pi` explicitly for the configured launcher.

## Install the skills with Home Manager

Add these inputs to your flake and pass `inputs` to your Home Manager modules
via `extraSpecialArgs = { inherit inputs; };`:

```nix
inputs.agent-skills.url = "github:joegoldin/agent-skills";
inputs.llm-agents.url = "github:numtide/llm-agents.nix";
```

This module configures all four agents. For one agent, keep its import and
matching `programs` block. Keep `agent-skills` for the shared configuration.

```nix
{ inputs, pkgs, ... }:
let
  agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  imports = with inputs.agent-skills.homeManagerModules; [
    agent-skills
    claude
    antigravity
    codex
    pi
  ];

  programs = {
    claude-nix = {
      enable = true;
      package = agents.claude-code;
    };
    antigravity-cli-nix = {
      enable = true;
      package = agents.antigravity-cli;
    };
    codex-nix = {
      enable = true;
      package = agents.codex;
    };
    pi.coding-agent.enable = true;
  };
}
```

Rebuild your Home Manager configuration, then launch the agents by name. This
flake supports x86-64 and ARM64 Linux and Apple Silicon macOS.

The shared module manages `~/.agents/skills` and translates
`programs.agent-skills.mcpServers` into each configured agent's format. It also
applies the shared working rules: Claude Code, Antigravity, and Codex keep their
built-in prompts, while Pi gets a full replacement prompt. The Pi profile adds
extensions, auto mode, and `/todos` for opening a worktree checklist in Rex.
The Claude module sets the skill listing budget, the Codex module sets the
model, effort, approvals, and sandbox defaults, and the Antigravity module
turns on notifications. You can override these defaults in your own module.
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
