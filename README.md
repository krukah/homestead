# homestead

My Macs, in a repo. [nix-darwin](https://github.com/nix-darwin/nix-darwin) for the
system, [home-manager](https://github.com/nix-community/home-manager) for my user,
Homebrew (driven by Nix) for GUI apps. One command builds a new Mac; one command
applies every change after that.

## New Mac

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/krukah/homestead/main/bootstrap.sh)
```

It asks which machine this is (`laptop` or `mini`), then: Command Line Tools →
Nix → clone this repo to `~/Code/homestead` → build → activate. Walk away. Re-run
it if anything fails partway; every step is idempotent.

(Use `bash <(curl …)`, not `curl … | bash`: the pipe takes the keyboard away from
the installers that need your password.)

## Day to day

Everything goes through `hs`:

| | |
|---|---|
| `hs switch` | build, show the package diff, activate |
| `hs build` | same, without activating (what *would* change) |
| `hs update` | bump all inputs (nixpkgs, nix-darwin, …), then switch |
| `hs upgrade` | upgrade Homebrew apps |
| `hs rollback` | back to the previous generation |
| `hs gc` | drop generations older than 30 days |
| `hs check` | evaluate every machine (catches typos on hosts you're not on) |
| `hs server up` | start the containers in `server/compose.yaml` |
| `hs drift` | list everything installed here that the config doesn't declare |

Making changes:

- **CLI tool:** add it to `modules/home/packages.nix` ([search](https://search.nixos.org/packages)), `hs switch`.
- **Mac app:** add the cask to `modules/darwin/homebrew.nix` (every Mac) or a profile, `hs switch`.
- **macOS setting:** `system.defaults` in `modules/darwin/system.nix` ([options](https://nix-darwin.github.io/nix-darwin/manual/)).
- **Dotfile a tool rewrites itself** (btop, Zed, Claude Code…): put it under `home/`,
  `git add` it, `hs switch`. It's symlinked to the live checkout, so editing
  `~/.config/zed/settings.json` *is* editing the repo. Commit when happy.
- **Try something once:** `, cowsay hi` runs any nixpkgs program without installing it.
- **New project:** `nix flake init -t ~/Code/homestead#rust` (or `node`, `python`,
  `go`, `haskell`, `zig`, `ocaml`, `scala`, `default`), then `direnv allow`. The
  project's toolchain loads whenever you `cd` in, pinned by its own `flake.lock`.

Flakes only see files git knows about: `git add` new files before `hs switch`.

The rule: install things by editing the repo, never with `brew install`,
`cargo install`, `npm -g`, `uv tool`, `curl | sh` or the App Store. (VS Code
extensions are the exception: Settings Sync owns them.) `hs drift` catches
anything that slipped past the rule: stray formulae, casks, App Store apps,
hand-installed binaries, extra rustup/Lean toolchains, undeclared Ollama
models, unmanaged launch agents, uncommitted config. It also runs every Monday
at 09:00 and posts a notification if it finds anything.

rustup and elan download toolchains outside Nix, so the global ones are pinned
by exact version in `modules/home/toolchains.nix` (`homestead.rust.toolchains`,
`homestead.lean.default`). Bump them there.

## What's here

```
homestead/
├── flake.nix              inputs + one darwinConfigurations entry per Mac
├── flake.lock             exact versions of everything; `hs update` bumps it
├── bootstrap.sh           fresh Mac → configured Mac
├── hosts/
│   ├── laptop.nix         daily driver: everything
│   ├── mini.nix           M5 Mac mini: home server
│   └── ci.nix             GitHub Actions runner (CI runs the real bootstrap)
├── modules/
│   ├── darwin/            system: Nix, macOS defaults, Touch ID sudo, Homebrew,
│   │   └── profiles/      workstation (all the apps) / server (always-on, LLMs)
│   └── home/              user: zsh, git, CLI tools, toolchains, dotfile links
├── home/                  live-editable dotfiles, mirror of $HOME
├── pkgs/hs.nix            the hs command
├── lint/                  `nix fmt` / `nix flake check`: formatter, linters, banned constructs
├── server/compose.yaml    containers for the mini (Open WebUI)
├── server/sisyphus/          the overnight sisyphus's sandbox image + verify gate
├── pkgs/sisyphus/             the overnight sisyphus itself (Rust)
└── templates/             per-project dev shells
```

## The mini

The `server` profile keeps it awake forever, restarts it after a power cut,
turns on SSH and Screen Sharing, and runs Ollama on the GPU as a launchd agent. OrbStack (on every Mac) runs containers,
databases included: `docker run -d -p 5432:5432 -e POSTGRES_PASSWORD=dev postgres`.

Once, after bootstrap: open the Tailscale app (menu bar), approve its system
extension when macOS asks, and sign in. It starts at login from then on.

Models are declared in `hosts/mini.nix` (`homestead.server.ollamaModels`) and
pulled in the background after `hs switch`; progress in
`~/Library/Logs/ollama-models.log`.

Open OrbStack once so its engine is running (after that it starts at login),
then:

```bash
hs server up
```

Open WebUI is now at http://localhost:3000. Once Serve is enabled for your
tailnet (Tailscale prints the link the first time), `hs switch` also shares it
from anywhere on the tailnet over HTTPS:

- Open WebUI: `https://mini.<tailnet>.ts.net`, with no login (single-user; only
  your tailnet devices can reach it)
- Ollama API: `https://mini.<tailnet>.ts.net:11434`, through a small Caddy
  proxy, because Ollama only answers requests addressed to localhost.

Knobs in `hosts/mini.nix`:

- `homestead.server.ollamaModels`: models to keep pulled.
- `homestead.server.gpuMemoryLimitMB`: let the GPU wire more RAM, so bigger
  models fit (leave ~8 GB for macOS).
- `homestead.server.sshKeys`: public keys allowed to SSH in.
- `homestead.server.linuxBuilder.enable`: a small NixOS VM that builds Linux
  packages and container images for the Mac.

For Ollama to come back after a power cut, someone has to be logged in:
System Settings → Users & Groups → Automatically log in (requires FileVault off;
that's the trade-off for an unattended box).

## Sisyphus, the overnight loop

On the mini, `sisyphus` (a launchd agent, `modules/darwin/sisyphus.nix`) works through
the `TASKS.md` of every repo in `homestead.sisyphus.repos`, around the clock, with
pi and the local `qwen3-coder:30b`. Write tasks as `- [ ] …` lines on the
repo's base branch; sisyphus picks up new ones within five minutes.

For each task: check the base verifies → pi plans it into subtasks → for each
subtask, pi implements it, `sisyphus-verify` checks it (`cargo check`, `clippy -D
warnings`, `cargo test`; `lake build`), and it's committed. `sorry`, `axiom`, `#[allow]`,
`#[ignore]` and `todo!()` are allowed as stepping stones.
Each pi run is a fresh process with no session, so nothing rots: all a step
knows is the plan, the commits so far, and the last verifier error.

- **Sandboxed:** every step is a new OrbStack container that sees only the
  sisyphus's own clone of the repo (`~/.local/state/sisyphus/work/`). Your checkout's
  working tree is never touched, and nothing is pushed to GitHub.
- **Results:** finished tasks land on a `sisyphus` branch in your checkout, with
  the task ticked in its TASKS.md. Review with `git log main..sisyphus`, merge what
  you like.
- **Circuit breakers:** 3 failed attempts at a subtask (or plan) and the task
  is rolled back with `git reset --hard`, the wreckage kept on
  `sisyphus-failed/<id>`, an entry added to `~/.local/state/sisyphus/FAILED.md`, and
  sisyphus moves on. Steps time out (45 min implement, 40 min verify). Diffs
  that delete tests, change theorem statements, switch off the Lean kernel or
  touch TASKS.md/toolchain files are rejected before verifying.
  Four failed tasks in a row pause it for an hour, with a notification.
- **Crash-proof:** state is checkpointed in SQLite (`~/.local/state/sisyphus/sisyphus.db`)
  before each step; after a crash or reboot it resumes the subtask it was on.
  If Ollama or OrbStack is down it waits, without burning attempts.

```bash
sisyphus status
```

```bash
sisyphus retry 12
```

```bash
tail -f ~/Library/Logs/sisyphus.log
```

Knobs (attempts, timeouts, container CPU/memory, model) are options in
`modules/darwin/sisyphus.nix`; set them in `hosts/mini.nix`.

## pi

[pi](https://pi.dev), the coding-agent harness, is on every Mac, already
pointed at the mini's Ollama: every chat model in `homestead.server.ollamaModels`
shows up as `ollama/<model>` (localhost on the mini, the tailnet elsewhere). It
starts on `qwen3-coder:30b`; change that in `home/.pi/agent/settings.json`, or
pick per run with `pi --model ollama/gpt-oss:20b`. For hosted models, `/login`
inside pi; the credentials stay in `~/.pi/agent/auth.json`, out of the repo.
Update pi with `hs update`, not `pi update self`.

## Moving the existing laptop over

The laptop was set up by the old Brewfile + stow bootstrap (commit `2782441`).
To switch it to this:

1. Check `homestead.user` in `hosts/laptop.nix` matches `id -un`
   (bootstrap offers to fix it if not).
2. `cd ~/Code/homestead && ./bootstrap.sh laptop`. It installs Nix, takes over
   `/opt/homebrew` without uninstalling anything, and replaces the stow links.
   Where stow linked a whole directory into the repo (e.g. `~/.config`), it
   becomes a real directory again with its contents copied out, so app state
   that was written through it (gh, gcloud, Claude…) is kept. Leftovers then
   show up as untracked files in `git status`; delete them once all is well.
3. Quit and uninstall Docker Desktop (and `colima`/`podman` if running):
   OrbStack is the only Docker engine now, and on first launch it offers to
   import Docker Desktop's images and containers.
4. Open a new terminal. Same prompt, same aliases; tools now come from Nix
   (`which rg` → `/etc/profiles/per-user/…`).
5. The old toolchain managers are no longer loaded and can go once you're
   happy: `~/.nvm`, `~/.sdkman`, `~/.ghcup`, `~/.oh-my-zsh`. `~/.rustup` and
   `~/.cargo` stay: Nix's rustup uses them.
6. Homebrew formulae that Nix now provides are still installed, but Nix's come
   first on PATH. `brew leaves` lists them. When ready, set
   `homebrew.onActivation.cleanup = "uninstall"` in `hosts/laptop.nix` and
   `hs switch` to remove everything not in the config. (If you run Postgres via
   `brew services`, migrate that first.)

## Not in the repo

OAuth tokens (`gh`, `gcloud`, `auth0`), AWS creds + SSO, SSH/GPG private keys,
Claude session state. They re-auth or come from 1Password on a new machine.
`~/.aws/config` and `~/.ssh/config` are intentionally untracked: tools rewrite
them in place, and a tracked copy would leak account IDs and hostnames into a
public repo.

API keys live in `~/.zshrc.local` (gitignored, sourced by `~/.zshrc`).

`~/.gitconfig` is a plain local file for anything `git config --global` writes;
identity and defaults live in `modules/home/git.nix`.

## CI

Every push and PR: evaluates every host and template (warnings fail it), runs
`nix fmt`'s checks, builds the `mini` and `laptop` systems on Apple silicon, and runs the real
`bootstrap.sh` on a clean macOS runner (host `ci`), then checks the result.

## Writing Nix here

One way to write each thing. `nix fmt` rewrites what it can and fails on the
rest; `nix flake check` (and CI) runs the same thing read-only.

- **Layout** is `nixfmt --strict`: the output depends only on the syntax tree,
  never on how the input was broken across lines.
- **Unused** bindings and arguments are deleted (deadnix). statix rewrites its
  anti-patterns (`x = x;` → `inherit x;`, `{ ... }:` → `_:`, …).
- **Lists** between `keep-sorted` markers stay sorted. Groups keep their heading
  comment; sorting happens inside each group.
- **Banned**, with the replacement (lint/rules.nix): `with` → `pkgs.foo`;
  `rec { }` → `let`; `<nixpkgs>` → a flake input; `pkgs.lib` → `lib`;
  `builtins.foo` → `lib.foo` whenever lib has it; impure builtins
  (`currentSystem`, `getEnv`, `fetch*`) → inputs; `"${pkg}/bin/x"` →
  `lib.getExe`; `if c then [ … ] else [ ]` → `lib.optionals` (or
  `optionalAttrs` / `mkIf`); string `+` → interpolation.
- **`lib.mkForce`** and `mkOverride` need a `# why` comment on the same line.
- **flake.lock** holds one copy of everything: inputs with their own nixpkgs
  must `follows` ours.
- **Eval warnings are errors** in CI and `hs check` (`abort-on-warn`), and
  deprecated package aliases don't evaluate (`allowAliases = false`).

## If you fork this

- `bootstrap.sh`: change `REPO_URL`.
- `hosts/*.nix`: your username (`homestead.user`).
- `modules/home/git.nix`: your name and email.

## License

MIT. Steal what's useful.
