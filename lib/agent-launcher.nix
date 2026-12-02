{
  pkgs,
  lib,
  modules,
  command,
  program,
  activation,
  agentDirectory,
  statePrelude,
  afterActivation ? (_: ""),
  toolPackages ? [ ],
}:
let
  # Render only the agent module's own files and activation fragment. Never
  # evaluate or run a full Home Manager activation from a CLI launcher.
  homeMarker = "__agent_skills_runtime_home__";
  profile =
    (lib.evalModules {
      specialArgs = {
        inherit pkgs;
        lib = lib.extend (
          _: _: {
            hm.dag.entryAfter = _: data: { inherit data; };
          }
        );
      };
      modules = modules ++ [
        ({ lib, ... }: {
          options = {
            home = {
              homeDirectory = lib.mkOption { type = lib.types.str; };
              file = lib.mkOption { type = lib.types.attrsOf lib.types.attrs; };
              activation = lib.mkOption { type = lib.types.attrsOf lib.types.attrs; };
              packages = lib.mkOption { type = lib.types.listOf lib.types.package; };
            };
            xdg = lib.mkOption {
              type = lib.types.attrs;
              default = { };
            };
            assertions = lib.mkOption {
              type = lib.types.listOf lib.types.attrs;
              default = [ ];
            };
          };
          config = {
            home.homeDirectory = homeMarker;
            programs.${program}.enable = true;
          };
        })
      ];
    }).config;
  activationText =
    lib.replaceStrings [ "${homeMarker}/${agentDirectory}" homeMarker ] [ ''"$agent_dir"'' ''"$HOME"'' ]
      (profile.home.activation.${activation}.data or "");
  files = builtins.removeAttrs profile.home.file [ ".agents/skills" ];
  linkFile =
    path: file:
    let
      target = lib.escapeShellArg (
        toString (file.source or (pkgs.writeText "agent-profile-file" file.text))
      );
      destination =
        if lib.hasPrefix "${agentDirectory}/" path then
          ''"$agent_dir"/${lib.escapeShellArg (lib.removePrefix "${agentDirectory}/" path)}''
        else
          ''"$HOME"/${lib.escapeShellArg path}'';
    in
    "link_profile_file ${target} ${destination}";
  skills = profile.home.file.".agents/skills".source;
  executable = lib.getExe' (builtins.head profile.home.packages) command;
  failed = lib.filter (check: !check.assertion) profile.assertions;
in
assert lib.assertMsg (failed == [ ]) (lib.concatMapStringsSep "\n" (check: check.message) failed);
pkgs.writeShellApplication {
  name = command;
  runtimeInputs = [ pkgs.coreutils ];
  # The fragments use variables and helpers from Home Manager's activation shell.
  text = ''
    umask 077
    ${statePrelude}
    run() { "$@"; }
    link_profile_file() {
      local source="$1" destination="$2" current previous_name source_name
      mkdir -p "$(dirname "$destination")"
      if [[ -L "$destination" ]]; then
        current=$(readlink "$destination")
        if [[ "$current" == /nix/store/* ]]; then
          previous_name="''${current#/nix/store/}"
          source_name="''${source#/nix/store/}"
          if [[ "''${previous_name#*-}" == "''${source_name#*-}" ]]; then
            ln -sfn "$source" "$destination"
          fi
        fi
        return 0
      fi
      if [[ ! -e "$destination" && ! -L "$destination" ]]; then
        ln -s "$source" "$destination"
      fi
    }
    # Install individual skills so an existing user skill directory is usable.
    skill_dir="$HOME/.agents/skills"
    if [[ ! -L "$skill_dir" ]]; then
      for skill in ${skills}/*; do
        link_profile_file "$skill" "$skill_dir/''${skill##*/}"
      done
    fi
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList linkFile files)}
    ${activationText}
    ${afterActivation homeMarker}
    # Skill commands must resolve from the agent's shell tool.
    export PATH=${lib.makeBinPath toolPackages}''${PATH:+:$PATH}
    exec ${executable} "$@"
  '';
}
