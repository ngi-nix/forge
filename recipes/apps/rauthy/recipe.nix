{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.rauthy;
  usageSnippets = forge-lib.snippets.usage app;

  rauthyStart = pkgs.writeShellApplication {
    name = "rauthy-start";
    runtimeInputs = [ pkgs.rauthy ];
    text = ''
      pub_host_port="''${RAUTHY_PUBLIC_URL#https://}"
      export PUB_URL="$pub_host_port"
      if [[ "$pub_host_port" == *:* ]]; then
        export RP_ORIGIN="https://$pub_host_port"
      else
        export RP_ORIGIN="https://$pub_host_port:443"
      fi
      exec rauthy serve \
        --config-file "$XDG_CONFIG_HOME/config.toml" \
        --secrets-file "$XDG_CONFIG_HOME/secrets.toml"
    '';
  };
in
{
  pkgs.rauthy = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.rauthy;
    };
  };

  apps.rauthy = {
    displayName = "Rauthy";
    description = "Lightweight OpenID Connect identity provider and passkey authentication server.";
    longDescription = ''
      Rauthy is a fast, lightweight Single Sign-On Identity and Access
      Management solution supporting OpenID Connect, OAuth 2.0, WebAuthn
      passkeys, and embedded Hiqlite state replication with minimal resource
      footprint.
    '';

    categories = with forge-lib.categories; [
      Authentication
      Security
    ];

    icon = ./icon.svg;

    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      ${usageSnippets.self-signed-certificate}

      Then open
      [${app.services.reverseProxy.localUrl}](${app.services.reverseProxy.localUrl})
      in your browser to access Rauthy, or
      [${app.services.reverseProxy.localUrl}/auth/v1/admin](${app.services.reverseProxy.localUrl}/auth/v1/admin)
      for the Admin UI (`${app.parameters.adminEmail}`, password
      `${app.services.components.rauthy.secrets.admin-password.value}` in local
      container/VM runs).

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://sebadob.github.io/rauthy/intro.html";
      source = "https://github.com/sebadob/rauthy";
      website = "https://sebadob.github.io/rauthy/";
    };

    ngi.grants = {
      Core = [
        "Rauthy"
      ];
    };

    parameters = {
      port = {
        value = 8080;
        description = "Internal HTTP port of Rauthy, served by the reverse proxy.";
      };
      adminEmail = {
        value = "admin@localhost";
        description = "Email address of the initial Rauthy administrator account.";
      };
    };

    services = {
      components.rauthy = {
        process = {
          command = rauthyStart;
          configData = {
            "config.toml" = {
              source = ./config.toml;
              path = "config.toml";
              parameters = [
                "port"
                "adminEmail"
              ];
            };
            "secrets.toml" = {
              source = ./secrets.toml;
              path = "secrets.toml";
              secrets = [
                "secret-raft"
                "secret-api"
                "encryption-key"
              ];
            };
          };
          environment = {
            RAUTHY_PUBLIC_URL = app.services.reverseProxy.publicUrl;
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
          };
        };
        secrets = {
          secret-raft = {
            value = "rauthy-insecure-raft-secret-1337";
            description = "Shared secret for Hiqlite Raft cluster communication.";
          };
          secret-api = {
            value = "rauthy-insecure-api-secret-1337";
            description = "Shared secret for Hiqlite internal API requests.";
          };
          encryption-key = {
            value = "M0NFQzhSSldCY01rckJNa1JYZ3g2NUFtSnNOVGdoU0E=";
            description = "Base64-encoded 32-byte encryption key for Rauthy secrets and cookies.";
            generator = "${pkgs.openssl}/bin/openssl rand -base64 32";
          };
          admin-password = {
            value = "rauthy-admin-pass123";
            description = "Bootstrap password for the initial Rauthy administrator account.";
            environment = "BOOTSTRAP_ADMIN_PASSWORD_PLAIN";
            generator = "${pkgs.openssl}/bin/openssl rand -base64 24";
          };
        };
        endpoints = {
          web = {
            port = app.parameters.port;
            proxy.path = "/";
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test.services = {
      nixosConfig.virtualisation.memorySize = 4096;
      script = ''
        curl="curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl -fsS https://localhost/auth/v1/health -o health.txt
        $curl -fsS https://localhost/auth/v1/.well-known/openid-configuration -o oidc.json
        grep -q '"authorization_endpoint"' oidc.json
        $curl -fsS -L https://localhost/auth/v1/ -o index.html
        grep -qi "rauthy" index.html
      '';
    };
  };
}
