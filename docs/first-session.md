# Start a Pi session

You need Nix with `nix-command` and `flakes` enabled. Home Manager is not required. The launcher uses your normal Pi configuration directory.

1. Open a terminal in a project directory and run `nix run github:joegoldin/agent-skills#pi`.
2. At the empty Pi prompt, press `?`. The shortcut guide opens. This confirms you reached the interactive launcher without making a model request.
3. To use a model, enter `/login` and follow the provider prompts if you have not signed in before.

The [runtime reference](reference.md) lists the other launchers and how to put them on `PATH`.
