# Why the profiles are shared

I keep my agent workflows here so I can switch between Claude Code, Antigravity
CLI, Codex, and Pi without teaching each one how I work. The same instructions
for handling a GitHub review thread, keeping a checklist in Rex, or editing a
paragraph are packaged in each agent's format.

The shared module manages `~/.agents/skills`, puts the commands skills rely on
(such as `re-shell`, `figr` and `pxd`) on your PATH, and translates
`programs.agent-skills.mcpServers` into each configured agent's format. It also
applies the shared working rules: Claude Code, Antigravity, and Codex keep their
built-in prompts, while Pi gets a full replacement prompt. It also sets the
[auto-mode rules](../modules/auto-mode-policy.nix) that Claude Code and Pi's
classifiers follow; your own `programs.agent-skills.autoMode` entries add to
them.

The launchers set the keys their profile manages. Login state and sessions stay in the agent’s usual config directory. Voice configuration, credentials and machine-specific rules belong in dotfiles.
