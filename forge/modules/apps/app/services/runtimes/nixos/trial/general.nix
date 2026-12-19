# NixOS VM configuration for trying the app: root login (password `root`,
# console autologin), DHCP, no firewall, and public port of the reverse proxy
# set to its forwarded port.
{
  app,
  forgeConfig,

  lib,
  ...
}:
{
  users.users.root.password = "root";

  services = {
    openssh.settings.PermitRootLogin = lib.mkForce "yes";
    openssh.settings.PasswordAuthentication = lib.mkForce true;
    getty.autologinUser = "root";
  };

  networking = {
    hostName = app.name;
    useDHCP = lib.mkForce true;
    firewall.enable = lib.mkForce false;
  };

  # The proxy is reached on its forwarded port on the host.
  forge.apps.${app.name} = lib.optionalAttrs app.services.reverseProxy.enable {
    reverseProxy.publicPort = app.services.reverseProxy.endpoint.forwardedPort;
  };

  system.stateVersion = forgeConfig.forge.nixosStateVersion;
}
