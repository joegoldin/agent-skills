# Install the skills with Home Manager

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
    pi
    claude
    antigravity
    codex
  ];

  programs = {
    pi.coding-agent.enable = true;
    claude-nix.enable = true;
    antigravity-cli-nix.enable = true;
    codex-nix.enable = true;
  };
}
```

Rebuild your Home Manager configuration, then launch the agents by name. This
flake supports x86-64 and ARM64 Linux and Apple Silicon macOS.

The Pi launcher uses the skills from its selected flake revision. If
`~/.agents/skills` contains an older copy with the same name, the packaged
copy wins without changing the file on disk. Personal skills with other names
and skills from trusted projects remain available. You do not need to rebuild
Home Manager to try `nix run github:joegoldin/agent-skills/<rev>#pi`.
