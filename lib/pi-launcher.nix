{
  pkgs,
  lib,
  piModule,
  toolPackages ? [ ],
}:
let
  # Evaluate the same Pi module as an installed profile, without activating home files.
  profile =
    (lib.evalModules {
      specialArgs = {
        inherit pkgs;
        osConfig = { };
      };
      modules = [
        piModule
        {
          options = {
            # Merge files by path so both the Pi and shared skills modules contribute.
            home = {
              file = lib.mkOption { type = lib.types.attrsOf lib.types.attrs; };
              homeDirectory = lib.mkOption { type = lib.types.str; };
              packages = lib.mkOption { type = lib.types.listOf lib.types.package; };
              activation = lib.mkOption { type = lib.types.attrs; };
            };
            xdg = lib.mkOption { type = lib.types.attrs; };
          };
          config = {
            # The permission engine expands ~ at runtime; no builder home in the profile.
            home.homeDirectory = "~";
            programs.pi.coding-agent.enable = true;
          };
        }
      ];
    }).config;
  keybindings =
    pkgs.writeText "pi-keybindings.json"
      profile.home.file.".pi/agent/keybindings.json".text;
in
pkgs.writeShellApplication {
  name = "pi";
  runtimeInputs = [ pkgs.coreutils ];
  text = ''
    agent_dir="''${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
    (umask 077; mkdir -p "$agent_dir")
    if [[ ! -e "$agent_dir/keybindings.json" && ! -L "$agent_dir/keybindings.json" ]]; then
      install -m 0600 ${keybindings} "$agent_dir/keybindings.json"
    fi
    ${pkgs.bash}/bin/bash ${./sync-skill-links.sh} ${profile.home.file.".agents/skills".source} refresh
    # Pi runs skill commands through its shell, which sees only this PATH.
    export PATH=${lib.makeBinPath toolPackages}''${PATH:+:$PATH}
    exec ${lib.getExe profile.programs.pi.coding-agent.installedPackage} "$@"
  '';
}
