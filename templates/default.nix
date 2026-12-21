# `nix flake init -t github:krukah/homestead#<name>` in a new project, then `direnv allow`.
let
  welcomeText = ''
    Dev shell ready. Run `direnv allow` and it loads every time you cd in.
    Add packages to devShells.default in flake.nix.
  '';
  template = path: description: { inherit path description welcomeText; };
in
{
  default = template ./default "Empty dev shell to add packages to";
  rust = template ./rust "Rust: cargo, clippy, rustfmt, rust-analyzer, nextest";
  node = template ./node "Node.js LTS + pnpm";
  python = template ./python "Python with uv, ruff, pyright";
  go = template ./go "Go with gopls, golangci-lint, delve";
  haskell = template ./haskell "Haskell: GHC, cabal, HLS";
  zig = template ./zig "Zig + zls";
  ocaml = template ./ocaml "OCaml: dune, ocaml-lsp, ocamlformat, utop";
  scala = template ./scala "Scala: scala-cli, sbt, metals, JDK 21";
}
