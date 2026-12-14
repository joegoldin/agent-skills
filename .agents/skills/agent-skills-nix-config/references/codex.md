# Codex

The dotfiles manage Codex declaratively through the `codex-nix` library and
Home Manager module.

## Config File

Codex reads its configuration from `~/.codex/config.toml` (TOML format). The home-manager module writes this file via an activation script that performs a TOML deep-merge: Nix-generated keys are applied on top of any existing file, so user-written keys (like `trust_level`) are preserved.

## codex-nix Library

The `codex-nix` repo provides these builders (available as `codexLib`):

| Builder | Purpose |
|---------|---------|
| `mkSkill` | Produces `$out/skills/<name>/SKILL.md` with frontmatter |
| `mkHook` | Pure attrset describing a hook entry (collected into `hooks.json`) |
| `mkAgent` | Produces `$out/agents/<name>.toml` |
| `mkPlugin` | Bundles skills + agents into a single buildEnv; hooks and mcpServers ride as passthru |
| `mkCodex` | Optional wrapper script with extra args / env vars |

## Home-Manager Module

Module path: `programs.codex-nix`

| Option | Type | Description |
|--------|------|-------------|
| `enable` | bool | Enable declarative Codex management |
| `package` | package | The codex package to install |
| `plugins` | list of packages | Plugin derivations from `mkPlugin` — skills/, agents/ merged via buildEnv |
| `settings` | attrs | Contents of `~/.codex/config.toml` — MCP servers from plugins merged on top |
| `extraPackages` | list of packages | Extra packages installed alongside codex |
| `agentsMd` | string | Contents of `~/.codex/AGENTS.md` (written only if non-empty) |

## Activation Behavior

The activation script (`copyCodexNixConfig`):

1. **config.toml** — If the file exists, converts existing TOML to JSON, deep-merges with generated config via `jq -s '.[0] * .[1]'`, converts back to TOML. If no file exists, copies the generated config directly. Permissions set to 600.
2. **hooks.json** — Legacy event keys are migrated under `hooks`, then generated hooks are merged on top.
3. **Agent TOML files** — Copied from collected plugin agent derivations into `~/.codex/agents/`.
4. **AGENTS.md** — Written from `agentsMd` option if non-empty.

The generated config always carries `features.daemon_auto_start = false`
unless `settings` overrides it. Codex >= 0.157 otherwise launches the TUI
through a background app-server daemon that needs a packaged CLI layout a Nix
store build lacks, failing with "this CLI has no complete local package".

## Key config.toml Options

```toml
approval_policy = "on-request"
sandbox_mode = "workspace-write"
web_search = "cached"
model_reasoning_effort = "medium"

[mcp_servers.my-server]
command = "/path/to/mcp-server"
args = ["--flag"]
```

## Custom Agents

Agents are TOML files in `~/.codex/agents/`. Built via `mkAgent`:

```toml
description = "What this agent does"
developer_instructions = "System prompt for the agent"
sandbox_mode = "read-only"          # optional

[mcp_servers.some-server]     # optional
command = "/path/to/server"
```

## Dotfiles Config

The dotfiles Codex configuration lives at:

```
modules/ai/codex.nix   # den.aspects.codex (imports the codex hm module)
```

The host sets `programs.codex-nix.enable` and `package`. This repository’s `homeManagerModules.codex` supplies plugins and settings, including `approval_policy` and `sandbox_mode`.

## Target Build

```sh
# Build the plugin standalone (quick check, from the agent-skills repo)
nix build .#codex-plugin
```
