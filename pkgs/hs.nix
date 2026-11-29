# `hs`: the one command for living with this repo day to day.
{
  lib,
  writeShellApplication,
  nh,
  jq,
}:
let
  drift = writeShellApplication {
    name = "hs-drift";
    runtimeInputs = [ jq ];
    text = lib.readFile ./hs-drift.sh;
  };
in
writeShellApplication {
  name = "hs";
  runtimeInputs = [ nh ];
  text = ''
    repo="''${HOMESTEAD_REPO:-$(cat /etc/homestead/repo 2>/dev/null || echo "$HOME/Code/homestead")}"
    host="''${HOMESTEAD_HOST:-$(cat /etc/homestead/host 2>/dev/null || true)}"

    usage() {
      cat <<EOF
    hs: manage this Mac from $repo (host: ''${host:-unknown})

      hs switch          build, show what changed, and activate
      hs build           build and show what would change, without activating
      hs update [input]  update flake inputs (all, or one), then switch
      hs upgrade         upgrade Homebrew casks (apps not set to self-update)
      hs rollback        go back to the previous generation
      hs gc              delete generations older than 30 days, free the store
      hs check           evaluate every machine in the repo (catches typos for all hosts)
      hs edit            open the repo in \$EDITOR
      hs server up|down|logs|ps
                         run the containers in server/compose.yaml (needs OrbStack)
      hs status          show host, repo and current generation
      hs drift           list everything installed here that the config doesn't declare
      hs sisyphus status|retry <id>
                         the mini's overnight coding loop (modules/darwin/sisyphus.nix)

    Extra arguments after the subcommand go to nh / nix.
    EOF
    }

    need_host() {
      if [[ -z "$host" ]]; then
        echo "hs: no host recorded in /etc/homestead/host; set HOMESTEAD_HOST" >&2
        exit 1
      fi
    }

    cmd="''${1:-help}"
    shift || true

    case "$cmd" in
      switch | s)
        need_host
        exec nh darwin switch "$repo" -H "$host" "$@"
        ;;
      build | b | diff)
        need_host
        exec nh darwin build "$repo" -H "$host" "$@"
        ;;
      update | u)
        need_host
        if [[ $# -gt 0 && "$1" != -* ]]; then
          input="$1"
          shift
          exec nh darwin switch "$repo" -H "$host" --update-input "$input" "$@"
        fi
        exec nh darwin switch "$repo" -H "$host" --update "$@"
        ;;
      upgrade)
        brew update
        exec brew upgrade --cask --greedy "$@"
        ;;
      rollback)
        exec sudo /run/current-system/sw/bin/darwin-rebuild --rollback "$@"
        ;;
      gc)
        exec nh clean all --keep-since 30d --keep 3 "$@"
        ;;
      check)
        exec nix flake check "$repo" --no-build --option abort-on-warn true "$@"
        ;;
      edit | e)
        cd "$repo"
        exec "''${EDITOR:-vi}" .
        ;;
      server)
        sub="''${1:-ps}"
        shift || true
        compose=(docker compose -f "$repo/server/compose.yaml")
        case "$sub" in
          up) exec "''${compose[@]}" up -d "$@" ;;
          logs) exec "''${compose[@]}" logs -f "$@" ;;
          *) exec "''${compose[@]}" "$sub" "$@" ;;
        esac
        ;;
      status)
        echo "host:       ''${host:-unknown}"
        echo "repo:       $repo"
        echo "generation: $(readlink /nix/var/nix/profiles/system 2>/dev/null || echo none)"
        echo "system:     $(readlink /run/current-system 2>/dev/null || echo none)"
        git -C "$repo" status --short --branch 2>/dev/null || true
        ;;
      drift)
        exec ${lib.getExe drift} "$@"
        ;;
      sisyphus)
        if ! command -v sisyphus >/dev/null; then
          echo "hs: sisyphus isn't enabled on this Mac (homestead.sisyphus.enable)" >&2
          exit 1
        fi
        exec sisyphus "$@"
        ;;
      help | -h | --help)
        usage
        ;;
      *)
        echo "hs: unknown command '$cmd'" >&2
        usage >&2
        exit 1
        ;;
    esac
  '';
}
