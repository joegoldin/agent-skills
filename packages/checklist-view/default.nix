{ pkgs }:
let
  # Shared by the skill sidecar and Pi's /todos executable override.
  src = builtins.fetchTarball {
    url = "https://codeload.github.com/joegoldin/markdown-todo-viewer/tar.gz/85dc41463f94e2fe03734d39761f41854269c7da";
    sha256 = "sha256-a0BAy+IfPIBA2WJC1kSc5HcfjYDS3Rq0ufeolz+g39c=";
  };
in
pkgs.callPackage "${src}/package.nix" { }
