# NixOS configuration of a real deployment of the `features` app, shared by
# deployment tests.
{ features }:
{
  imports = [ features.nixosModules.default ];
  forge.apps.features.reverseProxy.domain = "features.test";
  security.acme = {
    acceptTerms = true;
    defaults.email = "admin@features.test";
  };
}
