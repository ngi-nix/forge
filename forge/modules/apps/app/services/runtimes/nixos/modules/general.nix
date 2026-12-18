{
  app,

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
  forge.apps.${app.name} = lib.optionalAttrs app.services.reverseProxy.result.enable {
    reverseProxy.publicPort = app.services.reverseProxy.result.endpoint.forwardedPort;
  };

  system.stateVersion = "25.11";
}
