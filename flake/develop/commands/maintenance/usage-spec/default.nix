{
  writeShellApplication,
  coreutils,
  gitMinimal,
  gawk,
  gnutar,
  gzip,
  nix,
  usage,
}:

(writeShellApplication {
  name = "usage-spec";
  runtimeInputs = [
    coreutils
    gitMinimal
    gawk
    gnutar
    gzip
    nix
    usage
  ];
  text = builtins.readFile ./usage-spec.sh;
}).overrideAttrs
  (_: {
    meta.description = "make the usage spec of a program from its clap, structopt, cobra or Go `flag` definition";
  })
