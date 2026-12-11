{ lib, specialArgs, ... }:
{
  options.crossSystem = lib.mkOption {
    description = "Target system specification for cross-compilation.";
    type = lib.types.nullOr (
      lib.types.either lib.types.str (
        lib.types.submoduleWith {
          inherit specialArgs;
          shorthandOnlyDefinesConfig = true;
          modules = [
            {
              # Allow any other valid Nixpkgs system attributes
              # (e.g., `rustc`, `gcc`, `parsed`, `useLLVM`)
              freeformType = lib.types.attrsOf lib.types.anything;
              options = {
                config = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  example = "riscv64-unknown-linux-gnu";
                  description = "LLVM/GNU target triple passed to Nixpkgs' `lib.systems.elaborate`.";
                };
                system = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  example = "riscv64-linux";
                  description = "Nix double-style system string (optional if `config` is set).";
                };
                isStatic = lib.mkEnableOption "build statically linked binaries";
                libc = lib.mkOption {
                  type = lib.types.nullOr (
                    lib.types.enum [
                      "bionic"
                      "glibc"
                      "libSystem"
                      "msvcrt"
                      "musl"
                      "ucrt"
                    ]
                  );
                  default = null;
                  description = "Target C standard library implementation.";
                };
                useLLVM = lib.mkEnableOption "use LLVM/Clang toolchain instead of GCC";
              };
            }
          ];
        }
      )
    );
    apply =
      v:
      if builtins.isAttrs v then
        # Do not pass `null` values to Nixpkgs,
        # because some can be derived from others (eg. `libc`).
        lib.filterAttrs (_: x: x != null) v
      else
        v;
    default = null;
    example = {
      config = "riscv64-unknown-linux-musl";
      isStatic = true;
    };
  };
}
