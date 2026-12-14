---
name: nix-helper
description: Lint and format Nix code with statix and nixfmt while developing or reviewing it. Use when writing, changing or reviewing .nix files for correctness; for a format-only request just run nixfmt on the files asked about.
allowed-tools: Bash(statix:*) Bash(nixfmt:*)
---

# Nix helper

For a format-only request, run `nixfmt` on just the named files. Otherwise:

1. Run `statix check path/to/file.nix` once per changed file; `check` takes one target.
   In a review, report findings without editing.
2. After an edit, run `nixfmt` on the files you changed. For a read-only
   formatting check, use `nixfmt --check`. Evaluate or build the affected
   output as well: neither formatter nor linter checks module evaluation.

If the runtime exposes the `nixos` MCP server, use it to look up options and
packages; use `nixd` for definitions when available. Check the repository’s
locked inputs for the exact version or option a build will use.
