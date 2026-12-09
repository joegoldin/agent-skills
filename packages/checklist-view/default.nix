{ pkgs }:
let
  # Shared by the skill sidecar and Pi's /todos executable override.
  src = builtins.fetchTarball {
    url = "https://codeload.github.com/joegoldin/markdown-todo-viewer/tar.gz/4a5480373facc64eaa89b2ee388779d589b3be26";
    sha256 = "sha256-f90A888H477siRP0Ki4GQrCo2ZXjqo0wUNVdht829mo=";
  };
in
(pkgs.callPackage "${src}/package.nix" { }).overrideAttrs (old: {
  src = pkgs.applyPatches {
    name = "markdown-todo-viewer-source";
    inherit src;
    patches = [
      ./wheel-rows.patch
      ./quit-ctrl-d.patch
    ];
  };
  postInstall = old.postInstall + ''
    install -m755 ${./checklist-open.py} "$out/bin/checklist-open"
    install -m755 ${./checklist-visit.py} "$out/bin/checklist-visit"
    substituteInPlace "$out/bin/checklist-visit" --replace-fail '/usr/bin/env python3' '${pkgs.python3}/bin/python3'
    substituteInPlace "$out/bin/checklist-open" --replace-fail '/usr/bin/env python3' '${pkgs.python3}/bin/python3'
  '';
})
