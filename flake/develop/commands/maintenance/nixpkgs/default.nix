# Usage:
#   nixpkgs-build-failure-issue <package-name> <hydra-build-job-url> <ngi-project-issue-url>
#
# The `list-nixpkgs.nix` file lists the Nixpkgs packages of the NGI team, to
# check their build status in CI.
{
  lib,
  gh,
  writeShellApplication,
}:

writeShellApplication {
  name = "nixpkgs-build-failure-issue";
  runtimeInputs = [ gh ];
  text = lib.readFile ./nixpkgs-build-failure-issue.sh;
  meta.description = "create issue for Nixpkgs package build failure";
}
