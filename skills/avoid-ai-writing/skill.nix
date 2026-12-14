{ pkgs }:
{
  packages = [ (pkgs.callPackage ../../packages/vale-agent-skills { }) ];
}
