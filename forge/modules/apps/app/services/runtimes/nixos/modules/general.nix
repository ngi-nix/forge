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

  forge.apps.${app.name} = {
    useDefaultSecrets = true;
  }
  // lib.optionalAttrs app.services.reverseProxy.enable {
    # Use a self-signed certificate.
    reverseProxy.orderCertificate = false;
  };

  system.stateVersion = forgeConfig.forge.nixosStateVersion;
}
