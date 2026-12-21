{
  writeShellApplication,
  coreutils,
  curl,
  gitMinimal,
  gawk,
  gnutar,
  gzip,
  jq,
  nix,
}:

(writeShellApplication {
  name = "config-schema";
  runtimeInputs = [
    coreutils
    curl
    gitMinimal
    gawk
    gnutar
    gzip
    jq
    nix
  ];
  text = builtins.readFile ./config-schema.sh;
}).overrideAttrs
  (_: {
    meta.description = "make the JSON Schema of a configuration file from the Go struct of a program, or from SchemaStore";
  })
