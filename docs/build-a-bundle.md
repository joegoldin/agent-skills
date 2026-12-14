# Build a bundle

The CLI bundles are `pi-plugin`, `claude-plugin`, `antigravity-plugin`, and
`codex-plugin`. A build gives you a directory, not an installed plugin:

```fish
nix build github:joegoldin/agent-skills#pi-plugin
```

For Claude on the web or desktop, build the upload bundle instead:

```fish
nix build github:joegoldin/agent-skills#web-skills-zips
```

Upload the zip you want from `result/` under **Customize → Skills**. Each zip
contains one skill. Some skills rely on local tools and are meant for the CLI.

For example, the [avoid-ai-writing](../skills/avoid-ai-writing/SKILL.md) ZIP includes the portable prose checker. It can run the detector without native Vale and reports which checks it skipped. For the full set, use the [CLI package](../packages/vale-agent-skills/README.md).
