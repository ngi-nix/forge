# NixOS module part of the app: the `setup` script of the NixOS runtime, run
# once before the services.
{
  app,

  runtime,
  lib,
  ...
}:
let
  serviceUnits = map (name: name + ".service") (lib.attrNames app.services.components);
in
{
  systemd.services."${app.name}-setup" = lib.mkIf (runtime.setup != "") {
    description = "Setup service for ${app.name}.";
    wantedBy = [ "multi-user.target" ];
    before = [ "multi-user.target" ] ++ serviceUnits;
    requiredBy = serviceUnits;
    after = [ "network.target" ];
    path = runtime.packages;
    script = runtime.setup;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
  };
}
