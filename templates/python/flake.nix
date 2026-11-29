{
  description = "Python dev shell (uv, using the Nix interpreter)";

  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";

  outputs =
    { nixpkgs, ... }:
    let
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" "aarch64-linux" ] (
          system: f nixpkgs.legacyPackages.${system}
        );
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.python3
            pkgs.uv
            pkgs.ruff
            pkgs.pyright
          ];
          env = {
            # uv uses this interpreter instead of downloading its own.
            UV_PYTHON = nixpkgs.lib.getExe' pkgs.python3 "python3";
            UV_PYTHON_DOWNLOADS = "never";
          };
        };
      });
    };
}
