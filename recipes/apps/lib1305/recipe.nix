{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.lib1305;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  pkgs.lib1305 = {
    build.builders.identity = {
      enable = true;
      # TODO remove once https://github.com/NixOS/nixpkgs/pull/608891 is available
      derivation = pkgs.callPackage ../../_nixpkgs/lib1305/package.nix { };
    };
  };

  apps.lib1305 = {
    displayName = "lib1305";
    description = "Microlibrary for Poly1305 hashing.";
    longDescription = ''
      lib1305 is a C microlibrary for the Poly1305 one-time authenticator.

      It is intended to be called by larger multi-function libraries (such as traditional cryptographic libraries), including libraries in other languages via FFI.
      It takes responsibility for the details of Poly1305 computation, freeing up the calling libraries to concentrate on application-specific needs. Applications can also call lib1305 directly.
    '';
    categories = with forge-lib.categories; [ Security ];
    usage = ''
      First, ${usageSnippets.run-shell}.

      Then run tests or benchmarks:

      ```bash
      lib1305-test
      lib1305-speed
      ```

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://lib1305.cr.yp.to/api.html";
      source = "https://lib1305.cr.yp.to/download.html";
      website = "https://lib1305.cr.yp.to";
    };

    ngi.grants = {
      Core = [
        "lib1305"
      ];
    };

    programs = {
      runtimes.shell.enable = true;
      packages = [
        pkgs.lib1305
      ];
    };

    test.programs.script = ''
      lib1305-test
      lib1305-speed
    '';
  };
}
