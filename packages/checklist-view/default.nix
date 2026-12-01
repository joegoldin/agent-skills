{ pkgs }:
let
  # Shared by the skill sidecar and Pi's /todos executable override.
  src = builtins.fetchTarball {
    url = "https://codeload.github.com/joegoldin/markdown-todo-viewer/tar.gz/3f86a87ccd4970cc9b65681b9cc7fb0b8bf416ed";
    sha256 = "sha256-jIvN7hyfXIggRuldbwzSZluXMHF7coD7hkEjbjO1ysw=";
  };
in
(pkgs.callPackage "${src}/package.nix" { }).overrideAttrs (old: {
  postInstall = old.postInstall + ''
    install -m755 ${./checklist-open.py} "$out/bin/checklist-open"
    substituteInPlace "$out/bin/checklist-open" --replace-fail '/usr/bin/env python3' '${pkgs.python3}/bin/python3'
  '';
})
