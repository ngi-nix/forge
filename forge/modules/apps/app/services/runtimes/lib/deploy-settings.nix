# Settings which a deployment of the app can change, by name, each with its
# `description` and `example`.
#
# The NixOS runtime declares them as `forge.apps.<name>.<setting>` NixOS
# options, and the UI lists them (`forge/lib/ui-config.nix`).
{
  lib,
  app,
}:
lib.optionalAttrs app.services.reverseProxy.enable {
  "reverseProxy.domain" = {
    description = ''
      Domain name of the app, with a DNS record pointing to the server.
      A Let's Encrypt certificate is ordered for it.
    '';
    example = "${app.name}.example.org";
  };
}
// lib.concatMapAttrs (
  componentName: component:
  lib.mapAttrs' (
    secretName: _:
    lib.nameValuePair "secrets.${componentName}.${secretName}" {
      description = ''
        Absolute path to the file with the `${secretName}` secret of the `${componentName}` service.

        > [!WARNING]
        > Application secrets are generated on the target machine on its first start.
        > For production, manage the secrets with a secrets management tool, such as `agenix` or `sops-nix`.
      '';
      example = "/run/agenix/${app.name}-${secretName}";
    }
  ) component.secrets
) app.services.components
