# Why the profiles are shared

I keep my agent workflows here so I can switch between Pi, Claude Code, Antigravity
CLI, and Codex without teaching each one how I work. The same instructions
for handling a GitHub review thread or editing a paragraph are packaged in each
agent's format.

The shared module manages `~/.agents/skills`, puts the commands skills rely on
(such as `re-shell`, `figr` and `lint-prose`) on your PATH, and translates
`programs.agent-skills.mcpServers` into each configured agent's format. It also
applies the shared working rules: Pi gets a full replacement prompt, while Claude Code,
Antigravity, and Codex keep their built-in prompts. It also sets the
[auto-mode rules](../modules/auto-mode-policy.nix) for the Pi and Claude Code
classifiers; your own `programs.agent-skills.autoMode` entries add to
them.

The launchers set the keys their profile manages. Login state and sessions stay in the agent’s usual config directory. Voice configuration, credentials and machine-specific rules belong in dotfiles.
