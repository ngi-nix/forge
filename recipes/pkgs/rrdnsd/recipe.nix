{
  lib,
  pkgs,
  ...
}:

{
  pkgs.rrdnsd = {
    version = "0.3.1-unstable-2026-12-13";
    description = "Distributed monitoring for round-robin DNS load balancing and high availability.";
    homePage = "https://rrdnsd.eu";
    mainProgram = "rrdnsd";
    license = lib.licenses.agpl3Only;

    source = {
      git = "codeberg:FedericoCeratto/rrdnsd/10dcabe5ed37ef6557f8d4b9a449b5c5a792128a";
      hash = "sha256-RYKreWCqZajkJt1NLi5Kr5NEi+uBXw0BJYM9wsEkwwI=";
      patches = [ ./fix-nix-paths.patch ];
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-0E4HWE6FMGwuqGf9XPip/bc4La5/bwKqfFNf/rAINaQ=";
      packages.build = with pkgs; [
        makeWrapper
      ];
    };

    build.phases.install.script.post = ''
      wrapProgram $out/bin/rrdnsd \
        --prefix PATH : ${lib.makeBinPath [ pkgs.bind.dnsutils ]}
    '';

    build.extraAttrs = {
      cargoPatches = [ ./0001-add-cargo-lock.patch ];
      useNextest = true;
      # Skip `tests/integration.rs`, which invokes `sudo /usr/sbin/tc` and external DNS servers.
      cargoTestFlags = [
        "--lib"
        "--test"
        "functional"
      ];
    };

    test = {
      packages = with pkgs; [ curl ];
      script = ''
        cat > test.json <<'EOF'
        {
          "conf_version": 1,
          "local_node": "127.0.0.1:13333",
          "nodes": ["127.0.0.1:13333"],
          "nodes_protocol": "http",
          "services": [],
          "update_method": "nsupdate",
          "update_credentials": "",
          "update_resolvers": ["127.0.0.1:53"],
          "enable_fail_open": true,
          "api": { "enabled": true },
          "loglevel": "info"
        }
        EOF
        CONF="$PWD/test.json" rrdnsd &
        pid=$!
        trap 'kill "$pid" 2>/dev/null || true' EXIT

        curl --retry 10 --retry-max-time 10 --retry-all-errors -fsS http://127.0.0.1:13333/health -o health.txt
        grep -qx "ok" health.txt
        curl -fsS http://127.0.0.1:13333/dash -o dash.html
        grep -q "rrdnsd" dash.html
      '';
    };
  };
}
