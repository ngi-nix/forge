{
  config,
  lib,
  pkgs,
  ...
}:

{
  pkgs.happydomain = {
    version = "0.8.0-rc2-unstable-2026-12-28";
    description = "Web interface and API for easy DNS domain management across hosting providers.";
    homePage = "https://happydomain.org";
    mainProgram = "happyDomain";
    license = lib.licenses.agpl3Plus;

    source = {
      git = "gitlab:framagit.org/happyDomain/happyDomain/e1f167b9e09d94290eefc486bae0fe3b9d51c7e5";
      hash = "sha256-iIAZ2hdCZgMhyG14kNfW5SRI3njfdwfQFvDGVpdMY6A=";
    };

    build = {
      builders.go = {
        enable = true;
        vendorHash = "sha256-D1dhrwM3HbLDeLk6aknV6EpDpJ6x6K2LJITXn6Z8dYI=";
        subPackages = [ "./cmd/happyDomain" ];
        tags = [
          "netgo"
          "swagger"
          "web"
          "nomsgpack"
        ];
        ldflags = [
          "-s"
          "-w"
          "-X main.Version=${config.pkgs.happydomain.version}"
        ];
        packages.build = [
          pkgs.go-swag
          pkgs.nodejs_24
          pkgs.npmHooks.npmConfigHook
        ];
      };

      env = {
        CGO_ENABLED = "0";
      };

      extraAttrs = {
        npmDeps = pkgs.fetchNpmDeps {
          name = "happydomain-npm-deps";
          inherit (config.pkgs.happydomain.result.derivation) src;
          hash = "sha256-FNc4xwEzRYXANMpdduh6zL238NEktkYPvqHIV+k78mk=";
        };
        overrideModAttrs = old: {
          preBuild = "";
          nativeBuildInputs = builtins.filter (
            p: p != pkgs.npmHooks.npmConfigHook && p != pkgs.nodejs_24 && p != pkgs.go-swag
          ) (old.nativeBuildInputs or [ ]);
        };
      };

      phases = {
        # Ensure `go mod vendor` retains golang.org/x/tools/go/packages used by `//go:build ignore` generators.
        patch.script.post = ''
          cat > tools_vendor.go <<'EOF'
          //go:build tools

          package main

          import _ "golang.org/x/tools/go/packages"
          EOF
        '';
        build.script.pre = ''
          # Avoid triggering npm recursively inside `go generate` before Swagger schemas exist,
          # and keep the upstream-committed issuers.json instead of fetching CCADB live over HTTPS.
          sed -i '/npm run build/d;/npm run generate:api/d' web/assets.go web-admin/assets.go
          sed -i '/gen_caa_issuers\.go/d' generate.go

          mkdir -p web/src/lib/services/svcs.CAAPolicy web/src/lib/services/abstract.DomainVerification
          go generate ./...

          export PATH="$PWD/node_modules/.bin:$PATH"
          npm --workspace=@happydomain/web --offline exec svelte-kit -- sync
          npm --workspace=@happydomain/web --offline run generate:api
          sed -i "s/hey-api\.ts';/hey-api';/" web/src/lib/api-base/client.gen.ts
          npm --workspace=@happydomain/web --offline run build

          npm --workspace=@happydomain/web-admin --offline exec svelte-kit -- sync
          npm --workspace=@happydomain/web-admin --offline run generate:api
          sed -i "s/hey-api\.ts';/hey-api';/" web/src/lib/api-admin/client.gen.ts
          npm --workspace=@happydomain/web-admin --offline run build
        '';
      };
    };

    test.script = ''
      happyDomain --help
    '';
  };
}
