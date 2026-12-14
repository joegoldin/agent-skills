# agent-skills

I keep my coding agents’ skills and working rules here. When I switch from Pi to Claude Code, Codex, or Antigravity CLI, I want the same instructions for reviewing a pull request or checking a Nix change. This flake packages those instructions for each agent and puts the commands they need on `PATH`. You can run a configured agent without installing Home Manager.

## Try it in a project

With Nix and flakes enabled, run:

```fish
nix run github:joegoldin/agent-skills#pi
```

Press `?` at the empty prompt to see the shortcuts. After signing in, try `/skill:nix-helper` with a `.nix` file you want reviewed. You can also ask in plain language: Pi sees the names and descriptions of available skills and can read the one it needs. The slash command chooses it explicitly.

Replace `#pi` with `#claude`, `#codex`, or `#agy` for another agent. These launchers use the agent’s usual configuration directory, not a temporary home. Login state and sessions stay there; the launcher applies the settings its profile manages. If Home Manager already owns `~/.agents/skills`, update that installation before trying a newer launcher: Pi can find the older copy first.

## How a skill reaches the agent

Take [nix-helper](skills/nix-helper/SKILL.md). Its `SKILL.md` tells the agent when and how to check Nix code. Its [skill.nix](skills/nix-helper/skill.nix) supplies `statix` and `nixfmt` and declares a Nix language server and an MCP server. The [builders](lib/default.nix) discover the skill by its directory, package its instructions in each agent’s format, and collect its tools for the launcher. Adding a skill doesn’t require editing four lists. A [Claude web upload](docs/build-a-bundle.md) carries instructions and bundled files, not your local Nix tools.

The [shared module](modules/agent-skills.nix) handles the skills directory, working rules, and shared MCP settings. Runtime profiles decide how to apply them. For example, Pi gets a replacement prompt; Claude Code keeps its built-in prompt. The shared launcher uses Pi-Bolt by default; set `programs.pi.coding-agent.runtime = "bun"` in Home Manager to use Bun instead. The [Pi profile](modules/pi-profile.nix) also turns on the statusline, peer messaging, and Auto mode. A peer message can wake a session; it cannot approve a tool call.

[pi-nix](https://github.com/joegoldin/pi-nix) builds the Pi executable and its extensions. This repo configures them. My [dotfiles](https://github.com/joegoldin/dotfiles/blob/main/modules/ai/pi.nix) import the resulting module, select Pi-Bolt, and point dictation at the host’s recorder and credential files. You don’t need my dotfiles to use the skills.

## Start here

| What you need | Read |
| --- | --- |
| Try Pi or put several launchers on `PATH` | [First session](docs/first-session.md) and [launcher commands](docs/reference.md#launcher-commands) |
| Install one agent or all four | [Home Manager example](docs/install.md) |
| Use a skill in another installation or on Claude’s website | [Build a CLI bundle or upload ZIP](docs/build-a-bundle.md) |
| Find a skill or understand why Pi picked it | [Skill catalog](skills/) and [how Pi invokes skills](docs/reference.md#how-pi-invokes-skills) |
| Change a prompt, permission rule, or machine setting | [Shared profiles and host settings](docs/shared-profiles.md) |
| Add a skill and check that an agent can find it | [Authoring](.agents/skills/writing-agent-skills/SKILL.md), [discovery tests](.agents/skills/writing-agent-skills/testing.md), and [packaging](.agents/skills/agent-skills-nix-config/SKILL.md) |

For prose review, [avoid-ai-writing](skills/avoid-ai-writing/SKILL.md) describes how I edit; [`lint-prose`](packages/vale-agent-skills/README.md) runs the automated checks. The [temporal plugin](plugins/temporal/README.md) is packaged separately from the skill catalog and supplies timestamps during a session.

See [Attribution](ATTRIBUTION.md) for code credits and component licenses.
