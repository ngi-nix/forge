# NixOS test of a real deployment of the `features` app: its NixOS module
# (`nixosModules.default`) without the trial mode used by the NixOS VM and by
# other tests.
{
  pkgs,
  features,
}:
let
  common = {
    imports = [ features.nixosModules.default ];
    forge.apps.features.reverseProxy.domain = "features.test";
    # Certificate can't be ordered in the test, the self-signed one is kept.
    security.acme = {
      acceptTerms = true;
      defaults.email = "admin@features.test";
    };
    systemd.services."acme-order-renew-features.test".enable = false;
    systemd.timers."acme-renew-features.test".enable = false;
    networking.hosts."127.0.0.1" = [ "features.test" ];
    environment.systemPackages = [ pkgs.curl ];
  };
in
pkgs.testers.runNixOSTest {
  name = "forge-tests-apps-deployment";

  # Secrets are generated on first boot.
  nodes.generated = common;

  # One secret is provided as a file, as from a secrets manager.
  nodes.provided = {
    imports = [ common ];
    environment.etc."features-token".text = "provided-token";
    forge.apps.features.secrets.web.token = "/etc/features-token";
  };

  testScript = ''
    secrets = "/var/lib/forge/secrets/features/web"
    curl = "curl --insecure --silent --fail --retry 10 --retry-max-time 120 --retry-all-errors https://features.test/"


    def web(machine):
        machine.wait_for_unit("web.service")
        machine.wait_for_unit("nginx.service")
        return machine.succeed(curl).splitlines()


    def secret(machine, name):
        return machine.succeed(f"cat {secrets}/{name}").strip()


    start_all()

    with subtest("Secrets are generated on first boot"):
        lines = web(generated)
        token = secret(generated, "token")
        file_key = secret(generated, "file-key")
        assert token and token != "default-token", token
        assert file_key and file_key not in ("default-file-key", token), file_key
        generated.succeed(f"test $(stat --format %a {secrets}/token) = 600")
        assert f"token={token}" in lines, lines
        assert f"file-key={file_key}" in lines, lines
        assert f"conf-key={file_key}" in lines, lines

    with subtest("Public URL uses the domain"):
        assert "env-domain=features.test" in lines, lines
        assert "argv-url=https://features.test" in lines, lines
        assert "conf-url=https://features.test" in lines, lines

    with subtest("Generated secrets are kept after reboot"):
        generated.shutdown()
        generated.start()
        web(generated)
        assert secret(generated, "token") == token

    with subtest("Secret file is used instead of a generated secret"):
        lines = web(provided)
        assert "token=provided-token" in lines, lines
        provided.fail(f"test -e {secrets}/token")
        provided.succeed(f"test -s {secrets}/file-key")
  '';
}
