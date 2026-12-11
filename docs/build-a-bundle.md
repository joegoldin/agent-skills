# Build a bundle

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
