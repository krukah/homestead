# `sisyphus`, the mini's overnight coding loop (modules/darwin/sisyphus.nix).
{
  lib,
  rustPlatform,
  sqlite,
}:
rustPlatform.buildRustPackage {
  pname = "sisyphus";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./sisyphus;
    fileset = lib.fileset.unions [
      ./sisyphus/Cargo.toml
      ./sisyphus/Cargo.lock
      ./sisyphus/src
    ];
  };
  cargoLock.lockFile = ./sisyphus/Cargo.lock;
  # rusqlite links nixpkgs' SQLite here (its `bundled` copy is for `cargo build`).
  buildInputs = [ sqlite ];
  meta = {
    description = "TASKS.md -> plan -> implement -> verify -> commit, unattended";
    mainProgram = "sisyphus";
  };
}
