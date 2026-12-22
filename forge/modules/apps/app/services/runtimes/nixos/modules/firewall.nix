# NixOS module part of the app: opens the exposed endpoints in the firewall.
{
  app,

  lib,
  ...
}:
let
  endpoints = lib.concatLists (lib.attrValues app.services.derived.exposedEndpoints);

  # Ports of the endpoints with the transport-level `protocol`.
  ports =
    protocol:
    lib.unique (map (endpoint: endpoint.port) (lib.filter (e: e.protocol == protocol) endpoints));
in
{
  # Open the endpoints exposed to the users of the app.
  networking.firewall = {
    allowedTCPPorts = ports "tcp";
    allowedUDPPorts = ports "udp";
  };
}
