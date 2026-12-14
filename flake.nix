{
  description = "Agent skills, commands, and hooks for Claude, Antigravity, and Codex";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    llm-agents.url = "github:numtide/llm-agents.nix";
    claude-nix = {
      url = "github:joegoldin/claude-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    antigravity-cli-nix = {
      url = "github:joegoldin/antigravity-cli-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    codex-nix = {
      # github: (not git+ssh) so CI — garnix injects its app token for github:
      # refs but has no SSH key — and tokenized local nix can fetch it.
      url = "github:joegoldin/codex-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pi-nix = {
      # github: (not git+ssh) for the same reason codex-nix uses it — garnix
      # injects its app token for github: refs but has no SSH key.
      url = "github:joegoldin/pi-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ── re-shell reverse-engineering devShell inputs ──
    # Only the `devShells.<linux>.re-shell` output uses these; the plugin
    # builds do not. See ATTRIBUTION.md (schlarpc/re-shell).
    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Carries the macOS half of re-shell only: `lib.mkReShellVm` builds a
    # vfkit microVM so a Mac can enter the Linux shell. See lib/re-vm.nix.
    # SDK 27 must not follow a downstream host's older nixpkgs pin.
    nixpkgs-vfkit.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    vfkit-src = {
      url = "github:joegoldin/vfkit/usb-passthrough";
      flake = false;
    };
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      llm-agents,
      claude-nix,
      antigravity-cli-nix,
      codex-nix,
      pi-nix,
      pyproject-nix,
      uv2nix,
      pyproject-build-systems,
      microvm,
      vfkit-src,
      nixpkgs-vfkit,
      ...
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            pkgs = import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            };
            inherit system;
          }
        );

      # ── re-shell devShell plumbing ──
      # The RE toolchain is heavy, unfree, and Linux-only, so it ships as an
      # opt-in `nix develop .#re-shell` rather than riding into the plugin
      # buildEnv. These bindings are system-independent (they only read the
      # workspace files) and are forced only by the Linux devShells below.
      # x86_64-linux only: the toolchain is x86_64-centric and several tools
      # (e.g. aapt) have no aarch64-linux build, so an aarch64 shell would fail
      # to even evaluate.
      reShellSystems = [ "x86_64-linux" ];
      reWorkspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = ./.; };
      rePyOverlay = reWorkspace.mkPyprojectOverlay { sourcePreference = "wheel"; };
    in
    {
      packages = forAllSystems (
        { pkgs, ... }:
        let
          lib = pkgs.lib;
          mkLauncher =
            module: args:
            import ./lib/agent-launcher.nix (
              {
                inherit pkgs lib;
                modules = [
                  self.homeManagerModules.agent-skills
                  self.homeManagerModules.${module}
                ];
                toolPackages = skillTools;
              }
              // args
            );
          claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
          agyLib = import "${antigravity-cli-nix}/lib" { inherit pkgs lib; };
          codexLib = import "${codex-nix}/lib" { inherit pkgs lib; };
          piLib = import "${pi-nix}/lib" { inherit pkgs lib; };
          build = import ./lib/default.nix {
            inherit
              pkgs
              lib
              claudeLib
              agyLib
              codexLib
              piLib
              ;
          };

          skills = build.discoverSkills ./skills;
          # Commands the skills tell agents to run (re-shell, figr, pxd, ...).
          skillTools = build.skillPackagesOf skills;

          promptLib = import ./lib/prompt.nix { inherit lib; };
          sharedPromptText = promptLib.mkPrompt { layers = [ ./prompt/shared ]; };
          piPromptText = promptLib.mkPrompt {
            layers = [
              ./prompt/core
              ./prompt/shared
              ./prompt/pi
            ];
          };

          vibecad = pkgs.callPackage ./packages/vibecad { };
          pxd = pkgs.callPackage ./packages/pxd { };
          figr = pkgs.callPackage ./packages/figr { };
          lintProse = pkgs.callPackage ./packages/vale-agent-skills { };
          re-shell = pkgs.callPackage ./packages/re-shell { };

          # ── Claude plugin ──
          # Skill-owned tool packages (figr, pxd, vibecad, lint-prose,
          # re-shell) ride in via each skill's sidecar `packages`, not
          # extraPackages.
          claude-plugin = build.buildPlugin {
            name = "agent-skills";
            description = "Agent skills, commands, and agents";
            inherit skills;
            hooksDir = ./hooks;
            attributionFile = ./ATTRIBUTION.md;
          };

          # ── Antigravity plugin ──
          antigravity-plugin = build.buildAntigravityPlugin {
            name = "agent-skills";
            description = "Agent skills for Antigravity CLI";
            inherit skills;
            hooksDir = ./hooks;
            attributionFile = ./ATTRIBUTION.md;
          };

          # ── Codex plugin ──
          codex-plugin = build.buildCodexPlugin {
            name = "agent-skills";
            description = "Agent skills for Codex";
            inherit skills;
            hooksDir = ./hooks;
            attributionFile = ./ATTRIBUTION.md;
          };

          # ── pi package ──
          # Skills ride in as the same per-skill derivations the Claude
          # plugin ships, which is what makes the ~/.agents/skills double
          # load free (design §11, assumption A3).
          pi-plugin = build.buildPiPlugin {
            name = "agent-skills";
            description = "Agent skills for pi";
            inherit skills;
            extensionsDir = ./extensions;
            attributionFile = ./ATTRIBUTION.md;
          };

          # ── Cross-agent plugins (temporal) ──
          # Discovered from ./plugins; built per target. Exposed as
          # "<name>-<target>" packages (e.g. temporal-claude, temporal-codex).
          targetLibs = {
            claude = claudeLib;
            antigravity = agyLib;
            codex = codexLib;
            pi = piLib;
          };
          discoveredPlugins = build.discoverPlugins ./plugins;
          crossPlugins = lib.listToAttrs (
            lib.concatMap
              (
                target:
                map (p: {
                  name = "${p.name}-${target}";
                  value = build.mkCrossAgentPlugin {
                    def = p.raw { inherit pkgs lib target; };
                    inherit target;
                    targetLib = targetLibs.${target};
                    attributionFile = ./ATTRIBUTION.md;
                  };
                }) discoveredPlugins
              )
              [
                "claude"
                "antigravity"
                "codex"
                "pi"
              ]
          );

          perSkillPackages = lib.listToAttrs (
            map (s: {
              name = s.name;
              value = s.drv;
            }) skills
          );

          # ── Web/app uploadable skills bundle ──
          # One folder per skill (folder = zip root for the Claude web/app
          # "Customize > Skills" upload format). avoid-ai-writing ships its
          # Node detector vendored into scripts/ so it runs in the sandbox.
          web-skills = build.buildWebBundle {
            inherit skills;
            portableProse = lintProse.portable;
          };

          # One zip per skill (zip root = exactly one folder + one SKILL.md), the layout
          # the Claude web "Customize > Skills" upload UI requires. Published as a
          # garnix artifact (garnix.yaml `artifacts:`), replacing the GitHub workflow.
          web-skills-zips = pkgs.runCommand "web-skills-zips" { nativeBuildInputs = [ pkgs.zip ]; } ''
            mkdir -p $out staging
            cp -rL ${web-skills}/. staging/
            chmod -R u+w staging
            cd staging
            for name in */; do
              name="''${name%/}"
              zip -q -r -X "$out/$name.zip" "$name"
            done
          '';
        in
        perSkillPackages
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          vfkit-usb =
            nixpkgs-vfkit.legacyPackages.${pkgs.stdenv.hostPlatform.system}.callPackage ./packages/vfkit-usb
              {
                src = vfkit-src;
              };
        }
        // crossPlugins
        // {
          default = claude-plugin;
          inherit web-skills web-skills-zips;
          prompt-shared = pkgs.writeText "agent-skills-shared-prompt.md" sharedPromptText;
          prompt-pi = pkgs.writeText "agent-skills-pi-SYSTEM.md" piPromptText;
          lint-prose = lintProse;
          checklist-view = pkgs.callPackage ./packages/checklist-view { };
          claude = mkLauncher "claude" {
            command = "claude";
            program = "claude-nix";
            activation = "claudeSettingsCopy";
            agentDirectory = ".claude";
            statePrelude = ''agent_dir="''${CLAUDE_CONFIG_DIR:-$HOME/.claude}"'';
          };
          agy = mkLauncher "antigravity" {
            command = "agy";
            program = "antigravity-cli-nix";
            activation = "copyAntigravityCliConfig";
            agentDirectory = ".gemini/antigravity-cli";
            statePrelude = ''agent_dir="$HOME/.gemini/antigravity-cli"'';
          };
          codex = mkLauncher "codex" {
            command = "codex";
            program = "codex-nix";
            activation = "copyCodexNixConfig";
            agentDirectory = ".codex";
            statePrelude = ''agent_dir="''${CODEX_HOME:-$HOME/.codex}"'';
            # The Home Manager fragment renders absolute agent role paths at
            # eval time. Resolve only generated paths against the caller's state.
            afterActivation = marker: ''
              tmpFile=$(mktemp "$agent_dir/config.toml.XXXXXX")
              ${lib.getExe pkgs.yj} -tj < "$agent_dir/config.toml" \
                | ${lib.getExe pkgs.jq} --arg prefix '${marker}/.codex/' --arg root "$agent_dir/" '
                    if .agents then .agents |= map_values(
                      if type == "object" and ((.config_file // "") | startswith($prefix))
                      then .config_file |= ($root + ltrimstr($prefix)) else . end
                    ) else . end
                  ' \
                | ${lib.getExe pkgs.yj} -jt > "$tmpFile"
              mv "$tmpFile" "$agent_dir/config.toml"
            '';
          };
          pi = import ./lib/pi-launcher.nix {
            inherit pkgs lib;
            piModule = self.homeManagerModules.pi;
            toolPackages = skillTools;
          };
          inherit
            claude-plugin
            antigravity-plugin
            codex-plugin
            pi-plugin
            vibecad
            pxd
            figr
            re-shell
            ;
        }
      );

      apps = forAllSystems (
        { system, pkgs, ... }:
        pkgs.lib.genAttrs [ "pi" "claude" "agy" "codex" ] (name: {
          type = "app";
          program = pkgs.lib.getExe self.packages.${system}.${name};
        })
      );

      # ── re-shell reverse-engineering devShell ──
      # Faithful port of schlarpc/re-shell's dev environment: the general RE
      # toolchain plus the android/windows/web discipline tools, a uv2nix-built
      # Python venv, and the apk-mitm and webcrack Node tools. Entered with the
      # `re-shell` launcher (packages/re-shell, shipped by the reverse-engineering skill)
      # or `nix develop github:joegoldin/agent-skills#re-shell` directly.
      # Documented by the reverse-engineering skill and its references.
      devShells = nixpkgs.lib.genAttrs reShellSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          lib = pkgs.lib;
          # Pinned, not pkgs.python3: uv.lock's wheels stop at cp313, so on
          # 3.14 every package falls back to its sdist — slow where it works,
          # and a hard failure where the sdist omits a build system (jpype1
          # does). requires-python is >=3.13; the lock is what fixes it here.
          python = pkgs.python313;

          nodeModules = pkgs.importNpmLock.buildNodeModules {
            npmRoot = self;
            inherit (pkgs) nodejs;
          };

          pythonSet =
            (pkgs.callPackage pyproject-nix.build.packages {
              inherit python;
            }).overrideScope
              (
                lib.composeManyExtensions [
                  pyproject-build-systems.overlays.default
                  rePyOverlay
                  # Add dependency fixups here as needed, e.g.:
                  # (_final: prev: {
                  #   some-package = prev.some-package.overrideAttrs (old: {
                  #     buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.some-lib ];
                  #   });
                  # })
                ]
              );

          venv = pythonSet.mkVirtualEnv "re-env" reWorkspace.deps.default;

          # A dir-of-symlinks of common wordlists/rules linked into
          # $PWD/wordlists by the shellHook so cracking tools don't need
          # /nix/store paths. Add more entries here as needed.
          wordlists = pkgs.linkFarm "re-wordlists" [
            {
              name = "rockyou.txt";
              path = "${pkgs.rockyou}/share/wordlists/rockyou.txt";
            }
            {
              name = "seclists";
              path = "${pkgs.seclists}/share/wordlists/seclists";
            }
            {
              name = "john-password.lst";
              path = "${pkgs.john}/share/john/password.lst";
            }
            {
              name = "hashcat-rules";
              path = "${pkgs.hashcat}/share/doc/hashcat/rules";
            }
            {
              name = "john-rules";
              path = "${pkgs.john}/share/john/rules";
            }
            {
              # best64.rule ships with john (not this hashcat build)
              name = "best64.rule";
              path = "${pkgs.john}/share/john/rules/best64.rule";
            }
          ];
        in
        {
          re-shell = pkgs.mkShell {
            packages = [
              venv
              pkgs.uv
              pkgs.nodejs
              pkgs.importNpmLock.hooks.linkNodeModulesHook

              # --- General: native binary reverse engineering ---
              pkgs.ghidra # NSA's SRE suite (disassembler + decompiler)
              pkgs.radare2 # UNIX-like RE framework and CLI toolset
              pkgs.rizin # Modern fork of radare2
              pkgs.binwalk # Firmware/binary analysis and extraction
              pkgs.unblob # Recursive firmware extraction
              pkgs.gdb # Core dumps and live debugging
              pkgs.goresym # Go symbol, type, and build-info recovery
              pkgs.wabt # wasm2wat, wasm-objdump, wasm-decompile
              pkgs.ipsw # Apple firmware, Mach-O, and dyld shared cache tooling

              # --- General: dynamic instrumentation ---
              pkgs.frida-tools # frida, frida-ps, frida-trace, etc.

              # --- General: static analysis ---
              pkgs.yara # Pattern matching for malware research

              # --- General: network interception & discovery ---
              pkgs.mitmproxy # HTTPS man-in-the-middle proxy
              pkgs.wireshark-cli # tshark
              pkgs.nmap # Host/port/service discovery
              pkgs.avahi # avahi-browse - mDNS/DNS-SD discovery

              # --- General: utilities ---
              pkgs.unzip
              pkgs.p7zip
              pkgs.binutils # strings/nm/objdump/readelf
              pkgs.file
              pkgs.curl
              pkgs.jq
              pkgs.sqlite
              pkgs.openssl
              pkgs.upx # Executable packer/unpacker
              pkgs.unixtools.xxd
              pkgs.exiftool
              pkgs.innoextract # Inno Setup installer extraction
              pkgs.asar # Electron app.asar archives

              # --- General: display / monitor firmware ---
              pkgs.v4l-utils # edid-decode
              pkgs.ddcutil # DDC/CI VCP codes
              pkgs.i2c-tools # raw I2C frames

              # --- General: USB ---
              pkgs.libusb1 # backend for pyusb
              pkgs.usbutils # lsusb -v, usbhid-dump
              pkgs.hid-tools # hid-decode/hid-recorder/hid-replay

              # --- General: logic analyzer captures ---
              pkgs.sigrok-cli # Protocol decoders for UART/SPI/I2C/... recordings
              pkgs.pulseview # GUI for logic-analyzer captures and protocol decoding

              # --- General: password / hash cracking ---
              pkgs.hashcat
              pkgs.john # John the Ripper (Jumbo)

              # --- General: FPGA bitstream & netlist analysis ---
              pkgs.trellis # ecpunpack/ecppack (Lattice ECP5)
              pkgs.yosys
              pkgs.hal-hardware-analyzer

              # --- General: embedded / RP2040-RP2350 (Pico) firmware ---
              pkgs.picotool
              pkgs.pico-sdk
              pkgs.cmake
              pkgs.gcc-arm-embedded

              # --- Android: APK disassembly & manipulation ---
              pkgs.apktool
              pkgs.apkeditor
              pkgs.apksigner
              pkgs.apksigcopier
              pkgs.apkid
              pkgs.aapt
              pkgs.bundletool

              # --- Android: Java/DEX decompilation ---
              pkgs.jadx
              pkgs.dex2jar
              pkgs.bytecode-viewer

              # --- Android: dynamic instrumentation ---
              pkgs.jnitrace

              # --- Android: static analysis & security scanning ---
              pkgs.trueseeing
              pkgs.quark-engine
              pkgs.koodousfinder

              # --- Android: ADB & device interaction ---
              pkgs.android-tools # ADB + fastboot
              pkgs.scrcpy

              # --- Android: image & OTA tools ---
              pkgs.simg2img
              pkgs.sdat2img
              pkgs.payload-dumper-go
              pkgs.imgpatchtools

              # --- Windows: PE analysis & inspection ---
              pkgs.pe-bear
              pkgs.detect-it-easy # diec
              pkgs.imhex

              # --- Windows: .NET decompilation ---
              pkgs.ilspycmd
              pkgs.avalonia-ilspy # ILSpy

              # --- Windows: string & capability analysis ---
              pkgs.flare-floss # floss

              # --- Windows: memory forensics ---
              pkgs.volatility3

              # --- Windows: archive & installer extraction ---
              pkgs.cabextract
              pkgs.msitools # msiinfo/msiextract

              # --- Windows: signing & verification ---
              pkgs.osslsigncode

              # --- Windows: running Windows binaries ---
              pkgs.wineWow64Packages.stable
              pkgs.winetricks

              # --- Web: protocol buffers & gRPC ---
              pkgs.protobuf # protoc
              pkgs.protoscope
              pkgs.grpcurl
              pkgs.grpcui

              # --- Web: HTTP & TLS ---
              pkgs.curl-impersonate
              pkgs.httpie

              # --- Web: WebSocket ---
              pkgs.websocat

              # --- Web: HTML parsing ---
              pkgs.pup
            ];

            npmDeps = nodeModules;

            env = {
              GHIDRA_JAVA_HOME = "${pkgs.jdk}/lib/openjdk";
              GHIDRA_INSTALL_DIR = "${pkgs.ghidra}/lib/ghidra";
              PICO_SDK_PATH = "${pkgs.pico-sdk}/lib/pico-sdk";
              # pyusb resolves its backend with ctypes.util.find_library, which
              # finds nothing on NixOS. Point it at the shared object directly.
              LIBUSB1_SO = "${pkgs.libusb1}/lib/libusb-1.0.so";
              # Nix manages the venv; keep uv from creating/downloading its own.
              UV_NO_SYNC = "1";
              UV_PYTHON = "${venv}/bin/python";
              UV_PYTHON_DOWNLOADS = "never";
            };

            shellHook = ''
              unset PYTHONPATH
              if [ -d "$npmDeps/node_modules" ]; then
                linkNodeModulesHook
              fi
              # Stable wordlists/ symlink at the working dir (gitignored).
              ln -sfn ${wordlists} "$PWD/wordlists"
              # pyghidra/JPype spill large temp files into java.io.tmpdir; the
              # default /tmp tmpfs is too small and it crashes on big programs,
              # so keep JVM scratch working-dir-local (gitignored).
              mkdir -p "$PWD/tmp/jtmp"
              case "''${_JAVA_OPTIONS-}" in
                *-Djava.io.tmpdir=*) ;;
                *) export _JAVA_OPTIONS="-Djava.io.tmpdir=$PWD/tmp/jtmp''${_JAVA_OPTIONS:+ $_JAVA_OPTIONS}" ;;
              esac
              echo "re-shell RE environment loaded. See the reverse-engineering skill for tool docs."
            '';
          };
        }
      );

      checks = forAllSystems (
        { pkgs, system, ... }:
        let
          lib = pkgs.lib;
          mcp = import ./lib/mcp.nix { inherit lib; };
          # Fill submodule defaults exactly as the real option does.
          servers =
            (lib.evalModules {
              modules = [
                {
                  options.servers = lib.mkOption { type = lib.types.attrsOf mcp.normalizedModule; };
                  config.servers = {
                    ctx = {
                      command = "npx";
                      args = [
                        "-y"
                        "ctx"
                      ];
                    };
                    remote = {
                      url = "https://x/mcp";
                      headers.Authorization = "Bearer Y";
                      bearerTokenEnvVar = "TOK";
                    };
                    off = {
                      command = "nope";
                      disabled = true;
                    };
                  };
                }
              ];
            }).config.servers;
          claudeJson = pkgs.writeText "claude-mcp.json" (builtins.toJSON (mcp.mcpNativeFor "claude" servers));
          agyJson = pkgs.writeText "agy-mcp.json" (builtins.toJSON (mcp.mcpNativeFor "antigravity" servers));
          codexJson = pkgs.writeText "codex-mcp.json" (builtins.toJSON (mcp.mcpNativeFor "codex" servers));
          piJson = pkgs.writeText "pi-mcp.json" (builtins.toJSON (mcp.mcpNativeFor "pi" servers));
        in
        {
          mcp-standalone-tests = import ./tests/mcp-standalone-test.nix { inherit pkgs; };
          eval-mcp = pkgs.runCommand "eval-mcp" { nativeBuildInputs = [ pkgs.jq ]; } ''
            # disabled servers are omitted from every target
            jq -e 'has("off") | not' ${claudeJson} >/dev/null
            jq -e 'has("off") | not' ${agyJson} >/dev/null
            jq -e 'has("off") | not' ${codexJson} >/dev/null

            # stdio is identical across all four targets
            jq -e '.ctx.command == "npx" and (.ctx.args == ["-y","ctx"])' ${claudeJson} >/dev/null
            jq -e '.ctx.command == "npx"' ${agyJson} >/dev/null
            jq -e '.ctx.command == "npx"' ${codexJson} >/dev/null

            # claude remote → type:"http" + url + headers
            jq -e '.remote.type == "http" and .remote.url == "https://x/mcp" and .remote.headers.Authorization == "Bearer Y"' ${claudeJson} >/dev/null

            # antigravity remote → serverUrl (no url), + headers
            jq -e '.remote.serverUrl == "https://x/mcp" and (.remote | has("url") | not)' ${agyJson} >/dev/null

            # codex remote → url + bearer_token_env_var + http_headers (no headers/type)
            jq -e '.remote.url == "https://x/mcp" and .remote.bearer_token_env_var == "TOK" and .remote.http_headers.Authorization == "Bearer Y"' ${codexJson} >/dev/null
            jq -e '.remote | (has("type") | not) and (has("serverUrl") | not)' ${codexJson} >/dev/null

            # disabled servers are omitted from the pi target too
            jq -e 'has("off") | not' ${piJson} >/dev/null
            jq -e '.ctx.command == "npx" and (.ctx.args == ["-y","ctx"])' ${piJson} >/dev/null

            # pi remote -> native mcp.json: url + headers, the explicit
            # Authorization header winning over the bearer-token env var
            jq -e '.remote.url == "https://x/mcp" and .remote.headers.Authorization == "Bearer Y"' ${piJson} >/dev/null
            jq -e '.remote | (has("auth") | not) and (has("bearerTokenEnv") | not)' ${piJson} >/dev/null

            # pi must not inherit any other target's remote spelling
            jq -e '.remote | (has("type") | not) and (has("serverUrl") | not) and (has("bearer_token_env_var") | not) and (has("http_headers") | not)' ${piJson} >/dev/null

            touch $out
          '';

          skill-trigger-harness =
            pkgs.runCommand "skill-trigger-harness-tests" { nativeBuildInputs = [ pkgs.python3 ]; }
              ''
                cp -r ${./tests/skill-triggers} skill-triggers
                python3 -m unittest discover -s skill-triggers -p test_run.py -v
                touch $out
              '';

          sdd-helpers =
            pkgs.runCommand "sdd-helpers-tests"
              {
                nativeBuildInputs = [
                  pkgs.python3
                  pkgs.bash
                  pkgs.coreutils
                  pkgs.gawk
                  pkgs.git
                  pkgs.jujutsu
                ];
              }
              ''
                mkdir -p skills/subagent-driven-development tests
                cp -r ${./skills/subagent-driven-development/scripts} skills/subagent-driven-development/scripts
                chmod -R u+w skills/subagent-driven-development/scripts
                patchShebangs skills/subagent-driven-development/scripts
                cp ${./tests/sdd-helpers-test.py} tests/sdd-helpers-test.py
                python3 tests/sdd-helpers-test.py
                touch $out
              '';

          re-shell-launcher =
            pkgs.runCommand "re-shell-launcher-tests"
              {
                nativeBuildInputs = [
                  pkgs.python3
                  pkgs.bash
                  pkgs.coreutils
                  pkgs.ps
                ];
              }
              ''
                mkdir -p packages tests
                cp -r ${./packages/re-shell} packages/re-shell
                cp ${./tests/re-shell-test.py} tests/re-shell-test.py
                python3 tests/re-shell-test.py
                cp ${./tests/vfkit-usb-stop-test.py} tests/vfkit-usb-stop-test.py
                python3 tests/vfkit-usb-stop-test.py
                touch $out
              '';

          frontmatter-tests =
            let
              failures = import ./lib/frontmatter-tests.nix { inherit lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "frontmatter-tests" { } "touch $out"
            else
              throw "frontmatter tests failed: ${builtins.toJSON failures}";

          lint-tests =
            let
              failures = import ./lib/lint-tests.nix { inherit lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "lint-tests" { } "touch $out"
            else
              throw "lint tests failed: ${builtins.toJSON failures}";

          # Every shipped skill must load into pi without a diagnostic. The
          # agent-skills rules are strictly stricter than pi's, so this
          # should never fire — it fires only if that stops being true.
          pi-frontmatter =
            let
              lintLib = import ./lib/lint.nix { inherit lib; };
              build = import ./lib/default.nix {
                inherit pkgs lib;
                claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
              };
              skills = build.discoverSkills ./skills;
              offenders = lib.concatMap (
                s:
                map (w: "${s.name}: ${w}") (
                  lintLib.piSkillWarnings {
                    dirName = s.name;
                    inherit (s) parsed;
                  }
                )
              ) skills;
            in
            if offenders == [ ] then
              pkgs.runCommand "pi-frontmatter" { } "touch $out"
            else
              throw "pi frontmatter violations: ${builtins.toJSON offenders}";

          # ── A3 gate ──
          # pi de-duplicates skills by canonicalised real path BEFORE it
          # de-duplicates by name (skills.ts loadSkills: realPathSet is
          # consulted first, and a hit is skipped silently; a name hit that
          # is not a real-path hit raises a startup collision warning).
          # ~/.agents/skills and the pi package therefore cost nothing only
          # while both bottom out at the same skill-<name> derivation.
          # A cp -r in buildPiPlugin would still "work" and would still
          # de-duplicate — it would just print one warning per skill on every
          # session start. This check is the only thing that notices.
          pi-skill-realpath-identity =
            let
              piTree = self.packages.${system}.pi-plugin;
              claudeTree = self.packages.${system}.claude-plugin;
              build = import ./lib/default.nix {
                inherit pkgs lib;
                claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
              };
              skills = build.discoverSkills ./skills;
            in
            pkgs.runCommand "pi-skill-realpath-identity"
              {
                inherit piTree claudeTree;
                names = lib.concatStringsSep " " (map (s: s.name) skills);
                sources = lib.concatStringsSep " " (map (s: "${s.name}=${s.drv}") skills);
              }
              ''
                fail=0
                for pair in $sources; do
                  n="''${pair%%=*}"
                  drv="''${pair#*=}"
                  want="$(realpath "$drv/skills/$n/SKILL.md")"
                  got_pi="$(realpath "$piTree/skills/$n/SKILL.md")"
                  got_cc="$(realpath "$claudeTree/skills/$n/SKILL.md")"
                  if [ "$got_pi" != "$want" ]; then
                    echo "pi package copies '$n' instead of linking it:"
                    echo "  want $want"
                    echo "  got  $got_pi"
                    fail=1
                  fi
                  if [ "$got_pi" != "$got_cc" ]; then
                    echo "realpath drift between pi and claude trees for '$n':"
                    echo "  pi     $got_pi"
                    echo "  claude $got_cc"
                    fail=1
                  fi
                done
                [ "$fail" = 0 ] || exit 1
                touch $out
              '';

          # The pi manifest must be present and well-formed; pi's
          # readPiManifest returns null (and silently falls back to
          # convention directories) for anything it cannot parse.
          pi-package-manifest =
            let
              piTree = self.packages.${system}.pi-plugin;
            in
            pkgs.runCommand "pi-package-manifest" { nativeBuildInputs = [ pkgs.jq ]; } ''
              jq -e '.pi.skills == ["./skills"]' ${piTree}/package.json >/dev/null
              jq -e '.keywords | index("pi-package")' ${piTree}/package.json >/dev/null
              jq -e '.name == "agent-skills"' ${piTree}/package.json >/dev/null
              touch $out
            '';

          # Command-style skills are registered by Pi itself, not duplicated as prompts.
          pi-prompt-templates =
            let
              piTree = self.packages.${system}.pi-plugin;
            in
            pkgs.runCommand "pi-single-command-registration"
              {
                nativeBuildInputs = [
                  pkgs.jq
                  pkgs.bun
                ];
              }
              ''
                jq -e '(.pi.prompts // []) | length == 0' ${piTree}/package.json >/dev/null
                for name in brainstorming dotfiles-update; do
                  test -f ${piTree}/skills/$name/SKILL.md
                  test ! -e ${piTree}/prompts/$name.md
                done
                grep -qxF 'argument-hint: "[input or dependency repository]"' ${piTree}/skills/dotfiles-update/SKILL.md
                test ! -e ${piTree}/skills/nix-dotfiles
                grep -qF '$ARGUMENTS' ${piTree}/skills/dotfiles-update/SKILL.md
                grep -qxF 'disable-model-invocation: true' ${piTree}/skills/dotfiles-update/SKILL.md
                test ! -e ${piTree}/skills/using-agent-skills
                test ! -e ${piTree}/prompts/using-agent-skills.md
                test ! -e ${piTree}/skills/no-plan
                export HOME="$TMPDIR"
                bun ${./tests/pi-skill-commands.mjs} ${
                  pi-nix.packages.${system}.coding-agent-bun
                }/lib/node_modules ${piTree}
                touch $out
              '';

          rex-session-hooks =
            let
              packages = self.packages.${system};
              codexHook = lib.findFirst (
                entry: entry.hook.name == "agent-skills-session-start"
              ) null packages.codex-plugin._codex.hooks;
            in
            pkgs.runCommand "rex-session-hooks" { nativeBuildInputs = [ pkgs.jq ]; } ''
              mkdir bin
              cat >bin/rex <<'EOF'
              #!${pkgs.runtimeShell}
              [[ "$*" == "__internal session-start --agent $EXPECTED --feature-session-naming=false" ]] || exit 1
              echo "$EXPECTED fixture"
              EOF
              chmod +x bin/rex
              export PATH="$PWD/bin:$PATH" REX_BLOCK=block:00000000-0000-0000-0000-000000000001
              unset REX_SESSION
              export CLAUDE_PLUGIN_ROOT=${packages.claude-plugin}
              for EXPECTED in claude codex antigravity; do
                export EXPECTED
                case "$EXPECTED" in
                  claude) cmd=$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$CLAUDE_PLUGIN_ROOT/hooks/hooks.json") ;;
                  codex) cmd=${lib.escapeShellArg codexHook.hook.command} ;;
                  antigravity) cmd=$(jq -r '.hooks.SessionStart[0].hooks[0].command' ${packages.antigravity-plugin}/hooks.json) ;;
                esac
                result=$(bash -c "$cmd")
                test -n "$result"
                jq -e '.hookSpecificOutput == {hookEventName:"SessionStart", additionalContext:(env.EXPECTED + " fixture")}' <<<"$result"
                test -z "$(REX_BLOCK=bad bash -c "$cmd")"
              done
              touch $out
            '';

          pi-extensions =
            let
              piTree = self.packages.${system}.pi-plugin;
            in
            pkgs.runCommand "pi-extensions"
              {
                nativeBuildInputs = [
                  pkgs.jq
                  pkgs.bun
                ];
              }
              ''
                jq -e '.pi.extensions == ["./extensions"]' ${piTree}/package.json >/dev/null
                test -f ${piTree}/extensions/agent-skills-session-start.ts

                ! grep -Eq 'EXTREMELY_IMPORTANT|LEGACY_WARNING|Skill tool' \
                  ${piTree}/extensions/agent-skills-session-start.ts

                bun ${./tests/pi-terminal-context.mjs} ${piTree}/extensions/agent-skills-session-start.ts
                bun ${./tests/pi-todos.mjs} ${piTree}/extensions/todos.ts

                # Only type imports — a value import from @earendil-works
                # would fail to resolve from a /nix/store path.
                ! grep -E '^import[^t]' ${piTree}/extensions/agent-skills-session-start.ts \
                  | grep -q '@earendil-works'

                touch $out
              '';

          temporal-pi =
            let
              tree = self.packages.${system}.temporal-pi;
            in
            pkgs.runCommand "temporal-pi"
              {
                nativeBuildInputs = [
                  pkgs.bun
                  pkgs.jq
                ];
              }
              ''
                jq -e '.name == "agent-skills-temporal"' ${tree}/package.json >/dev/null
                jq -e '.pi.extensions == ["./extensions"]' ${tree}/package.json >/dev/null
                test -f ${tree}/extensions/temporal.ts
                test -f ${tree}/skills/temporal/SKILL.md

                # the pi build must not drag in the Python the hook targets need
                test ! -e ${tree}/bin/python3

                # behaviour parity with temporal.py: the three env knobs and
                # both stamp forms must be present
                grep -qF 'TEMPORAL_INTERVAL' ${tree}/extensions/temporal.ts
                grep -qF 'TEMPORAL_TTL_DAYS' ${tree}/extensions/temporal.ts
                grep -qF 'TEMPORAL_STATE_DIR' ${tree}/extensions/temporal.ts
                grep -qF 'post-compaction time check' ${tree}/extensions/temporal.ts
                grep -qF 'unix_ms=' ${tree}/extensions/temporal.ts
                bun ${./tests/temporal-pi.mjs} ${tree}/extensions/temporal.ts

                touch $out
              '';

          # Design §14: every skill must build for all four targets. This
          # catches the failure mode where one target's mkSkill silently
          # drops a skill whose frontmatter it cannot model.
          skills-all-four-targets =
            let
              build = import ./lib/default.nix {
                inherit pkgs lib;
                claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
              };
              skills = build.discoverSkills ./skills;
            in
            pkgs.runCommand "skills-all-four-targets"
              {
                trees = lib.concatStringsSep " " [
                  "claude=${self.packages.${system}.claude-plugin}"
                  "antigravity=${self.packages.${system}.antigravity-plugin}"
                  "codex=${self.packages.${system}.codex-plugin}"
                  "pi=${self.packages.${system}.pi-plugin}"
                ];
                names = lib.concatStringsSep " " (map (s: s.name) skills);
                expected = toString (builtins.length skills);
              }
              ''
                fail=0
                for pair in $trees; do
                  t="''${pair%%=*}"
                  tree="''${pair#*=}"

                  # Mail.app and its local index are available only on macOS.
                  test ${
                    if pkgs.stdenv.hostPlatform.isDarwin then "-f" else "! -e"
                  } "$tree/skills/apple-mail/SKILL.md"

                  # every discovered skill is present, with a non-empty SKILL.md
                  for n in $names; do
                    f="$tree/skills/$n/SKILL.md"
                    if [ ! -f "$f" ]; then
                      echo "MISSING: $t is missing skill '$n'"
                      fail=1
                    elif [ ! -s "$f" ]; then
                      echo "EMPTY: $t ships an empty SKILL.md for '$n'"
                      fail=1
                    fi
                  done

                  # and no target ships extras or drops any
                  got=$(ls -1 "$tree/skills" | wc -l)
                  if [ "$got" != "$expected" ]; then
                    echo "COUNT: $t ships $got skills, expected $expected"
                    fail=1
                  fi
                done
                [ "$fail" = 0 ] || exit 1
                echo "all $expected skills present in all four targets"
                touch $out
              '';

          launcher-skill-upgrades =
            let
              previous = pkgs.runCommand "agent-skills-tree" { } ''
                mkdir -p $out/{avoid-ai-writing,prose-craft}
                touch $out/{avoid-ai-writing,prose-craft}/SKILL.md
              '';
              launchers = with self.packages.${system}; [
                claude
                agy
                codex
                pi
              ];
            in
            pkgs.runCommand "launcher-skill-upgrades" { } ''
              ${pkgs.bash}/bin/bash ${./tests/launcher-skill-upgrades.sh} ${previous} ${lib.escapeShellArgs (map lib.getExe launchers)}
              touch $out
            '';

          agent-launchers =
            pkgs.runCommand "agent-launchers-test"
              {
                nativeBuildInputs = [
                  pkgs.jq
                  pkgs.yj
                ];
              }
              ''
                export HOME="$TMPDIR/home with spaces"
                mkdir -p "$HOME"
                for pass in 1 2; do
                  ${lib.getExe self.packages.${system}.claude} --version
                  ${lib.getExe self.packages.${system}.agy} --version
                  ${lib.getExe self.packages.${system}.codex} --version
                done
                jq -e '.skillListingBudgetFraction == 0.04' "$HOME/.claude/settings.json"
                agy_settings="$HOME/.gemini/antigravity-cli/settings.json"
                if [ -e "$agy_settings" ]; then
                  jq -e 'has("notifications") | not' "$agy_settings"
                fi
                yj -tj < "$HOME/.codex/config.toml" | jq -e --arg home "$HOME" '
                  .model == "gpt-5.6-sol" and .sandbox_mode == "workspace-write"
                  and (.agents["nix-analyzer"].config_file == ($home + "/.codex/agents/nix-analyzer.toml"))
                '
                test -s "$HOME/.codex/agents/nix-analyzer.toml"
                test -s "$HOME/.agents/skills/avoid-ai-writing/references/prose-craft.md"
                test -s "$HOME/.claude/CLAUDE.md"
                test -s "$HOME/.gemini/config/rules/agent-skills-shared.md"
                touch "$out"
              '';

          pi-launcher =
            let
              pi = lib.getExe self.packages.${system}.pi;
            in
            pkgs.runCommand "pi-launcher-test" { nativeBuildInputs = [ pkgs.jq ]; } ''
              export HOME="$TMPDIR/home"
              unset PI_CODING_AGENT_DIR
              profile="$HOME/.pi/agent"
              mkdir -p "$profile"
              printf '%s\n' '{"sentinel":true,"defaultModel":"old"}' > "$profile/settings.json"

              ${pi} --version
              test ! -e "$HOME/.pi/agent-skills"
              jq -e '
                .sentinel == true and .defaultModel == "gpt-6.3-astra" and .tuiMode == "fullscreen"
                and (.enabledModels | index("openai/gpt-6.3-astra") != null and all(startswith("openai/gpt-6.2-") | not))
                and .chatView == "full" and .chatShortcut == "alt+shift+c"
                and (.extensions | index("-builtin:mcp") != null)
                and (.packages | any(endswith("-agent-skills-pi-complete")))
                and (.packages | any(endswith("-agent-skills-temporal-pi-complete")))
              ' "$profile/settings.json"
              jq -e '
                (.["tui.editor.deleteWordBackward"] | index("ctrl+w") != null)
                and .["tui.altScreen.previousPrompt"] == "ctrl+up"
                and .["tui.altScreen.nextPrompt"] == "ctrl+down"
                and .["tui.altScreen.lastUserPrompt"] == "ctrl+shift+up"
                and .["tui.altScreen.bottom"] == "ctrl+shift+down"
              ' "$profile/keybindings.json"
              jq -e '.permission.path["~/.pi/agent/auth.json"] == "ask"' \
                "$profile/extensions/pi-permission-system/config.json"

              export PI_CODING_AGENT_DIR="$HOME/custom-pi"
              ${pi} --version
              jq -e '.defaultModel == "gpt-6.3-astra"' "$PI_CODING_AGENT_DIR/settings.json"
              cmp "$profile/keybindings.json" "$PI_CODING_AGENT_DIR/keybindings.json"
              touch "$out"
            '';

          pi-peer-wakeups =
            let
              profile = import ./tests/pi-peer-wakeups.nix {
                inherit pkgs lib;
                piModule = self.homeManagerModules.pi;
                coreModule = pi-nix.homeManagerModules.coding-agent;
              };
              agent = pi-nix.packages.${system}.coding-agent-bun;
              runtime = pi-nix.packages.${system}.ext-pi-custom;
              bun = pi-nix.inputs.nixpkgs.legacyPackages.${system}.bun;
            in
            if profile.failures == [ ] then
              pkgs.runCommand "pi-peer-wakeups"
                {
                  nativeBuildInputs = [ bun ];
                  NODE_PATH = "${agent}/lib/node_modules";
                }
                ''
                  export HOME="$TMPDIR/home"
                  mkdir -p "$HOME"
                  bun ${./tests/pi-peer-wakeups.mjs} ${runtime.src} \
                    ${agent}/lib/node_modules/@earendil-works/pi-coding-agent \
                    ${lib.getExe bun} ${profile.inboundTrigger}
                  touch $out
                ''
            else
              throw "peer wakeup profile tests failed: ${builtins.toJSON profile.failures}";

          module-tests =
            let
              failures = import ./modules/module-tests.nix { inherit pkgs lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "module-tests" { } "touch $out"
            else
              throw "module tests failed: ${builtins.toJSON failures}";

          prompt-tests =
            let
              failures = import ./lib/prompt-tests.nix { inherit lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "prompt-tests" { } "touch $out"
            else
              throw "prompt tests failed: ${builtins.toJSON failures}";

          prompt-budget =
            let
              promptLib = import ./lib/prompt.nix { inherit lib; };
              prompts = {
                core = promptLib.mkPrompt { layers = [ ./prompt/core ]; };
                shared = promptLib.mkPrompt { layers = [ ./prompt/shared ]; };
                pi-delta = promptLib.mkPrompt { layers = [ ./prompt/pi ]; };
                pi-full = promptLib.mkPrompt {
                  layers = [
                    ./prompt/core
                    ./prompt/shared
                    ./prompt/pi
                  ];
                };
              };
              limits = {
                core = {
                  words = 100;
                  characters = 650;
                };
                shared = {
                  words = 300;
                  characters = 1900;
                };
                pi-delta = {
                  words = 40;
                  characters = 250;
                };
                pi-full = {
                  words = 420;
                  characters = 2700;
                };
              };
              check =
                name: limit:
                let
                  text = prompts.${name};
                  words = promptLib.wordCount text;
                  characters = builtins.stringLength text;
                in
                lib.optional (
                  words > limit.words
                ) "${name}: ${toString words} words exceeds ${toString limit.words}"
                ++ lib.optional (
                  characters > limit.characters
                ) "${name}: ${toString characters} characters exceeds ${toString limit.characters}";
              failures = lib.concatLists (lib.mapAttrsToList check limits);
            in
            if failures == [ ] then
              pkgs.runCommand "prompt-budget" { } "touch $out"
            else
              throw "prompt budget exceeded: ${lib.concatStringsSep "; " failures}";

          skill-style-tests =
            let
              failures = import ./lib/skill-style-tests.nix { inherit lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "skill-style-tests" { } "touch $out"
            else
              throw "skill style tests failed: ${builtins.toJSON failures}";

          # writing-skills' rules as a gate: short descriptions that parse as
          # YAML, no shouted imperatives.
          skill-style =
            let
              style = import ./lib/skill-style.nix { inherit lib; };
              names = lib.attrNames (
                lib.filterAttrs (n: t: t == "directory" && builtins.pathExists (./skills + "/${n}/SKILL.md")) (
                  builtins.readDir ./skills
                )
              );
              failures = lib.concatMap (
                name:
                style.check {
                  inherit name;
                  text = builtins.readFile (./skills + "/${name}/SKILL.md");
                }
              ) names;
            in
            if failures == [ ] then
              pkgs.runCommand "skill-style" { } "touch $out"
            else
              throw "skill style: ${lib.concatStringsSep "; " failures}";

          prompt-lint-tests =
            let
              failures = import ./lib/prompt-lint-tests.nix { inherit lib; };
            in
            if failures == [ ] then
              pkgs.runCommand "prompt-lint-tests" { } "touch $out"
            else
              throw "prompt lint tests failed: ${builtins.toJSON failures}";

          # The governing rule from the design's §12, as a build gate: prompt
          # fragments state policy, never inventory. Skill names come from the
          # real tree, so adding a skill immediately widens the ban.
          prompt-inventory =
            let
              promptLib = import ./lib/prompt.nix { inherit lib; };
              promptLint = import ./lib/prompt-lint.nix { inherit lib; };
              build = import ./lib/default.nix {
                inherit pkgs lib;
                claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
              };
              skillNames =
                map (s: s.name) (build.discoverSkills ./skills)
                ++ map (p: p.name) (build.discoverPlugins ./plugins);
              layers = {
                core = ./prompt/core;
                shared = ./prompt/shared;
                pi = ./prompt/pi;
              };
              checkFragment =
                layer: dir: name:
                let
                  prefix = "prompt/${layer}/${name}";
                  nameFailure = lib.optional (
                    !promptLib.validateFragmentName name
                  ) "${prefix}: file name must match NN-kebab-case.md";
                  termFailures = map (v: "${prefix}: ${v.rule}: ${v.term}") (
                    promptLint.lint {
                      inherit skillNames;
                      text = promptLib.readFragment dir name;
                    }
                  );
                in
                nameFailure ++ termFailures;
              failures = lib.concatLists (
                lib.mapAttrsToList (
                  layer: dir: lib.concatMap (checkFragment layer dir) (promptLib.fragmentNames dir)
                ) layers
              );
            in
            if failures == [ ] then
              pkgs.runCommand "prompt-inventory" { } "touch $out"
            else
              throw "prompt fragments state inventory, not policy:\n  ${lib.concatStringsSep "\n  " failures}";

          # core/ replaces pi's default prompt and must never be appended to
          # the agents that ship equivalent guidance built in.
          prompt-layering =
            let
              promptLib = import ./lib/prompt.nix { inherit lib; };
              core = promptLib.mkPrompt { layers = [ ./prompt/core ]; };
              shared = promptLib.mkPrompt { layers = [ ./prompt/shared ]; };
              piPrompt = promptLib.mkPrompt {
                layers = [
                  ./prompt/core
                  ./prompt/shared
                  ./prompt/pi
                ];
              };
              failures =
                lib.optional (core == "") "core layer is empty"
                ++ lib.optional (shared == "") "shared layer is empty"
                ++ lib.optional (
                  !(lib.hasInfix (lib.removeSuffix "\n" shared) piPrompt)
                ) "pi prompt does not contain the shared layer verbatim"
                ++ lib.optional (lib.hasInfix (lib.removeSuffix "\n" core) shared) "shared layer contains core content; core is pi-only";
            in
            if failures == [ ] then
              pkgs.runCommand "prompt-layering" { } "touch $out"
            else
              throw "prompt layering: ${lib.concatStringsSep "; " failures}";

          eval-prompt-fanout = import ./tests/prompt-fanout-test.nix { inherit pkgs; };

          skills-lint =
            let
              build = import ./lib/default.nix {
                inherit pkgs lib;
                claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
              };
              skills = build.discoverSkills ./skills;
              # toJSON forces every parsed/linted field deeply.
              summary = builtins.toJSON (
                map (s: {
                  inherit (s) name;
                  inherit (s.meta) description;
                  tools = s.meta.allowed-tools;
                  agents = map (a: a.name) (s.meta.agentSpecs or [ ]);
                }) skills
              );
            in
            pkgs.runCommand "skills-lint"
              {
                inherit summary;
                passAsFile = [ "summary" ];
              }
              ''
                cp "$summaryPath" $out
              '';

          checklist-view =
            pkgs.runCommand "checklist-view-test"
              {
                nativeBuildInputs = [
                  pkgs.python3
                  pkgs.tmux
                ];
              }
              ''
                export HOME="$TMPDIR"
                python3 ${./tests/checklist-navigation.py} ${./packages/checklist-view/checklist-visit.py}
                python3 ${./tests/checklist-placement.py} ${./packages/checklist-view/checklist-open.py}
                python3 ${self.packages.${system}.checklist-view.src}/tests/terminal.py ${
                  lib.getExe self.packages.${system}.checklist-view
                }
                touch "$out"
              '';

          # Exercise the combined CLI and its pinned upstream engines.
          lint-prose = pkgs.callPackage ./packages/vale-agent-skills { };
        }
      );

      # ── Re-exported home-manager modules ──
      homeManagerModules = {
        claude =
          {
            lib,
            pkgs,
            ...
          }:
          let
            build = import ./lib/default.nix {
              inherit pkgs lib;
              claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            };
            skills = build.discoverSkills ./skills;
            skillPermissions = map (s: "Skill(agent-skills:${s.name})") skills;
            claudePlugins = map (p: self.packages.${pkgs.stdenv.hostPlatform.system}."${p.name}-claude") (
              build.discoverPlugins ./plugins
            );
          in
          {
            imports = [ "${claude-nix}/modules/home-manager.nix" ];
            programs.claude-nix.package =
              lib.mkDefault
                llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;
            programs.claude-nix.plugins = lib.mkBefore (
              [ self.packages.${pkgs.stdenv.hostPlatform.system}.claude-plugin ] ++ claudePlugins
            );
            programs.claude-nix.extraPermissions.allow = skillPermissions;
            programs.claude-nix.extraHooks = build.foldClaudeHooks (
              map (p: p.passthru.claudeHooks or { }) claudePlugins
            );
            programs.claude-nix.statusLine.enable = true;
            # The default listing budget truncates this collection's skill descriptions.
            programs.claude-nix.skills.skillListingBudgetFraction = lib.mkDefault 0.04;
            # Fall through to Sonnet if the primary model is unavailable.
            # Additive + rebuild-safe (unlike a declared `model`/`effortLevel`,
            # which would re-assert on every rebuild and clobber an in-session
            # /model or /effort switch — those are intentionally left unset).
            programs.claude-nix.fallbackModel = [ "claude-sonnet-5" ];

            # Preferences that were only ever runtime state in
            # ~/.claude/settings.json, so a fresh config dir (a container, a
            # new machine, an extraAccounts wrapper) started without them.
            # Both are set-and-forget rather than per-session, so declaring
            # them costs nothing to the rebuild-clobber caveat above.
            #
            # Auto permission mode and the fullscreen renderer are deliberately
            # absent: claude-nix defaults to both as of the bump below.
            programs.claude-nix.voice = {
              enabled = true;
              mode = "tap";
            };
            # Accept the multi-agent usage warning up front; until it is set,
            # auto mode prompts before every workflow run.
            programs.claude-nix.workflows.skipUsageWarning = true;
          };

        antigravity =
          {
            lib,
            pkgs,
            ...
          }:
          let
            build = import ./lib/default.nix {
              inherit pkgs lib;
              claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            };
            antigravityPlugins = map (
              p: self.packages.${pkgs.stdenv.hostPlatform.system}."${p.name}-antigravity"
            ) (build.discoverPlugins ./plugins);
          in
          {
            imports = [ "${antigravity-cli-nix}/modules/home-manager.nix" ];
            programs.antigravity-cli-nix.package =
              lib.mkDefault
                llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli;
            programs.antigravity-cli-nix.plugins = lib.mkBefore (
              [ self.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-plugin ] ++ antigravityPlugins
            );
          };

        codex =
          {
            lib,
            pkgs,
            ...
          }:
          let
            build = import ./lib/default.nix {
              inherit pkgs lib;
              claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            };
            codexPlugins = map (p: self.packages.${pkgs.stdenv.hostPlatform.system}."${p.name}-codex") (
              build.discoverPlugins ./plugins
            );
          in
          {
            imports = [ "${codex-nix}/modules/home-manager.nix" ];
            programs.codex-nix.package =
              lib.mkDefault
                llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.codex;
            programs.codex-nix.plugins = lib.mkBefore (
              [ self.packages.${pkgs.stdenv.hostPlatform.system}.codex-plugin ] ++ codexPlugins
            );
            programs.codex-nix.settings = lib.mkBefore {
              approval_policy = "on-request";
              sandbox_mode = "workspace-write";
              model = "gpt-5.6-sol";
              model_reasoning_effort = "xhigh";
            };
          };

        pi =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          let
            build = import ./lib/default.nix {
              inherit pkgs lib;
              claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            };
            piPlugins = map (p: self.packages.${pkgs.stdenv.hostPlatform.system}."${p.name}-pi") (
              build.discoverPlugins ./plugins
            );
            piPackages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.pi-plugin ] ++ piPlugins;
            piExtensions = pi-nix.packages.${pkgs.stdenv.hostPlatform.system};
          in
          {
            imports = [
              pi-nix.homeManagerModules.coding-agent
              self.homeManagerModules.agent-skills
              ./modules/pi-profile.nix
            ];
            # pi loads a package directory wholesale — its skills, prompt
            # templates, and extensions in one entry. Local absolute paths
            # are a first-class package source, so the store paths go in
            # directly with no npm or git round trip.
            #
            # Caveat, inherited from upstream (design §7): `settings` is
            # types.attrs and is jq-merged into ~/.pi/agent/settings.json on
            # every launch, so a Nix-declared key wins over an interactive
            # change to that key. Same trade-off as modules/ai/codex.nix.
            #
            # Ordinary peer Pi sessions load the same packages and permission
            # system through settings. No child-specific extension list or
            # cross-session permission routing is needed.
            programs.pi.coding-agent.environment.PI_CHECKLIST_VIEWER.value =
              lib.getExe
                self.packages.${pkgs.stdenv.hostPlatform.system}.checklist-view;
            programs.pi.coding-agent.settings.packages =
              map toString piPackages
              ++ lib.optional config.programs.pi.coding-agent.autoMode.enable (
                toString config.programs.pi.coding-agent.autoMode.package
              );

            # Hosts can replace this list. Features with dedicated pi-nix
            # options (auto mode, statusline, intercom, pi-custom) are enabled
            # by the profile instead.
            programs.pi.coding-agent.extensionPackages = lib.mkDefault [
              # Diagnostics only: left on, its formatter and autofixer
              # rewrite files the agent just wrote, outside the agent's view.
              (
                let
                  lens = piExtensions.ext-pi-lens;
                in
                lens
                // {
                  passthru = lens.passthru // {
                    configFiles."extensions/pi-lens.json" = {
                      format.enabled = false;
                      autofix.enabled = false;
                    };
                  };
                }
              )
              # Search only through the ChatGPT subscription pi is signed
              # into. An explicit provider is strict, so a failed search
              # errors rather than falling back to Exa or another service.
              (
                let
                  webAccess = piExtensions.ext-pi-web-access;
                in
                webAccess
                // {
                  passthru = webAccess.passthru // {
                    configFiles."web-search.json".provider = "openai";
                  };
                }
              )
              piExtensions.ext-pi-mcp-adapter
              piExtensions.ext-aliou-pi-synthetic
            ];
          };

        agent-skills =
          {
            lib,
            pkgs,
            ...
          }:
          let
            build = import ./lib/default.nix {
              inherit pkgs lib;
              claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            };
          in
          {
            # Pi and another runtime can both import this function module.
            key = "${self}/homeManagerModules/agent-skills";
            # Skill commands (re-shell, figr, pxd, ...) on the login shell's
            # PATH, which Pi, Codex, Antigravity and a person at a terminal
            # all use. After the agent's own package: the launchers take the
            # first entry as the agent executable.
            home.packages = lib.mkAfter (build.skillPackagesOf (build.discoverSkills ./skills));
            imports = [
              ./modules/agent-skills.nix
              ./modules/auto-mode-policy.nix
            ];
            programs.agent-skills.enable = lib.mkDefault true;
            programs.agent-skills.plugins = lib.mkBefore [
              self.packages.${pkgs.stdenv.hostPlatform.system}.claude-plugin
            ];
          };
      };

      # ── Re-exported libs ──
      # System-keyed, with one system-agnostic function alongside: mkReShellVm
      # takes a host system as an argument rather than being indexed by one,
      # because the runner it returns is a darwin package wrapping a Linux
      # guest and neither system alone names it.
      lib =
        forAllSystems (
          { pkgs, ... }:
          {
            claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
            agyLib = import "${antigravity-cli-nix}/lib" {
              inherit pkgs;
              lib = pkgs.lib;
            };
            codexLib = import "${codex-nix}/lib" {
              inherit pkgs;
              lib = pkgs.lib;
            };
            piLib = import "${pi-nix}/lib" {
              inherit pkgs;
              lib = pkgs.lib;
            };
          }
        )
        // {
          # The macOS `re-shell` VM. Called by packages/re-shell's launcher with
          # the directory it was run in, so the runner is built per invocation.
          mkReShellVm = import ./lib/re-vm.nix { inherit nixpkgs microvm; };
        };

      # ── Positive list of claude-targeted plugin packages ──
      # Same set the homeManagerModules.claude wires into
      # programs.claude-nix.plugins. Exposed so downstream consumers
      # (claude-container's image build) can take the canonical list
      # without filtering by name suffix — a future skill named
      # `something-claude` would otherwise sneak into the container
      # under that pattern.
      claudePlugins = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          build = import ./lib/default.nix {
            inherit pkgs;
            lib = pkgs.lib;
            claudeLib = import "${claude-nix}/lib" { inherit pkgs; };
          };
          discoveredPlugins = build.discoverPlugins ./plugins;
        in
        [ self.packages.${system}.claude-plugin ]
        ++ map (p: self.packages.${system}."${p.name}-claude") discoveredPlugins
      );
    };
}
