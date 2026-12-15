{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.pi.coding-agent;
  modelsJson = pkgs.writeText "pi-models.json" (
    builtins.toJSON {
      providers = config.programs.agent-skills.pi.providers;
    }
  );
in
{
  options.programs.agent-skills.pi.providers = lib.mkOption {
    type = lib.types.attrsOf lib.types.attrs;
    default = { };
    description = "Pi provider definitions. Use environment names or commands for credentials, never literal secrets.";
  };

  config = lib.mkIf cfg.enable {
    programs.pi.coding-agent = {
      runtime = lib.mkDefault "bolt";
      chatView = lib.mkDefault "full";
      chatShortcut = lib.mkDefault "alt+shift+c";
      statusline = {
        enable = true;
        barWidth = 8;
        # A ChatGPT plan reports only its weekly window; with nothing beside
        # it, it should show from the start rather than from 50% used.
        sevenDayThreshold = 0;
      };
      environment = {
        PI_SKIP_VERSION_CHECK.value = "1";
        PI_AUTOMODE_NO_STATUS_SLOT.value = "1";
        # A multiplexed pane may set no SSH variables despite a remote client.
        # OSC 52 reaches the viewing terminal instead of the server's clipboard.
        PI_CLIPBOARD_OSC52.value = "1";
        # pi-lens otherwise downloads language servers and linters into
        # ~/.pi-lens at runtime; it uses whatever the project's devshell puts
        # on PATH instead.
        PI_LENS_DISABLE_LSP_INSTALL.value = "1";
        PI_LENS_DISABLE_TOOL_INSTALL.value = "1";
      };
      autoMode = {
        enable = true;
        classifierModel = "openai/gpt-6-luna";
        allowInsideWorkingDirectory = true;
        # No deniedPaths: they deny outright, and nothing the user says can
        # clear them. Credential reads are a soft deny in the shared policy,
        # and the asks below put the riskiest ones in front of the user.
        # The shared classifier policy covers persistence-related writes.
        protectedPaths = [ ];
        permissions.ask = [
          "bash(*/.ssh/id_*)"
          "bash(*/agent/auth.json*)"
          "bash(*/.credentials.json*)"
          "write(*.env)"
          "edit(*.env)"
        ];
        log.enable = true;
        # A classifier block asks first, with a notification; left unanswered
        # it stands after 30s, so an unattended run carries on.
        askOnBlock = {
          enable = true;
          timeoutSeconds = 30;
        };
        # Let the classifier answer `external_directory` asks (a write to /tmp,
        # a read in a sibling repo) instead of prompting for every one. `path`
        # stays excluded: the agenix and auth.json asks below go to the user,
        # never to the classifier, and a link may never turn one into an allow.
        permissionSystem.delegationExcludedSurfaces = [ "path" ];
        permissionSystem.settings = {
          debugLog = false;
          permissionReviewLog = true;
          yoloMode = false;
          permission = {
            # Unlisted tools fall to the default `"*": "ask"`, and every ask
            # costs a classifier call. These two cannot do harm: `todo` edits
            # the agent's own task list, and a `read` outside the working
            # directory still asks through external_directory below, so in
            # practice this frees only /nix/store reads.
            read = "allow";
            todo = "allow";
            # Auto mode answers the ask for any other external path.
            external_directory = {
              "*" = "ask";
              "/nix/store" = "allow";
              "/nix/store/*" = "allow";
            };
            path = {
              "/run/agenix/*" = "ask";
              "/proc/*/environ" = "ask";
              "${config.home.homeDirectory}/.pi/agent/auth.json" = "ask";
            };
          };
        };
      };
      # OSC 7501 reports status; the terminal owns alerts and focus policy.
      # Do not add a parallel desktop-notification extension here.
      foreignSkills.enable = true;
      minimap.enable = lib.mkDefault true;
      custom.enable = true;
      messaging = {
        enable = true;
        # Ordinary peers receive new work as sends, not just correlated replies.
        # Waking a turn does not grant authority to the sender.
        inboundTrigger = lib.mkDefault "always";
        askTimeoutSeconds = 300;
      };
      settings = lib.mkBefore {
        # The OpenAI provider offers Sign in with ChatGPT.
        defaultProvider = "openai";
        defaultModel = "gpt-6.3-astra";
        # Ctrl+P cycles only these; /model still lists every provider. Exact
        # references, because a glob such as `openai/*` is also checked against
        # bare model IDs and so matches OpenRouter's `openai/gpt-…` models.
        enabledModels = [
          "openai/gpt-6.3-astra"
          "openai/gpt-6.2-sol"
          "openai/gpt-6-luna"
          "cerebras/qwen-3.8-27b"
          "synthetic/hf:zai-org/GLM-5.3"
          "synthetic/hf:zai-org/GLM-5.3-Flash"
          "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1214"
          "synthetic/hf:moonshotai/Kimi-K3.1-Pro"
          "synthetic/hf:thinkingmachines/Inkling-2-Mini"
          "synthetic/hf:Amazon-FMR/Ergo"
        ];
        # Use the adapter for both shared .mcp.json and Pi's own MCP file.
        extensions = [ "-builtin:mcp" ];
        defaultThinkingLevel = "medium";
        # Fullscreen owns the mouse, which is what lets a click on a tool card
        # expand or collapse just that card; regular mode leaves the mouse to
        # the terminal. The transcript is printed when pi exits.
        tuiMode = "fullscreen";
        enableAnalytics = false;
        quietStartup = true;
        # Built in since pi 0.99.0 but registered inactive. MCP servers reach
        # the model through codemode's searchTools() by default.
        defaultTools = [ "+codemode" ];
      };
    };

    home.file.".pi/agent/keybindings.json".text = builtins.toJSON {
      "tui.altScreen.previousPrompt" = "ctrl+up";
      "tui.altScreen.nextPrompt" = "ctrl+down";
      "tui.altScreen.lastUserPrompt" = "ctrl+shift+up";
      "tui.altScreen.bottom" = "ctrl+shift+down";
      "tui.editor.deleteWordBackward" = [
        "ctrl+w"
        "alt+backspace"
        "ctrl+backspace"
      ];
    };
    # Pi's models option only seeds an absent file; activation also applies edits.
    home.activation.piModelsJson = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent"}
      run install -m 0600 ${modelsJson} ${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent/models.json"}
    '';
  };
}
