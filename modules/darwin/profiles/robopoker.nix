# robopoker (github.com/krukah/noether-labs), served from this Mac instead of AWS:
# Postgres, the MCCFR trainer, the analysis backend, the web app, the Chipzen bot
# and nightly database dumps, each a launchd agent. They run from the checkout at
# ~/Code/rbp and its `cargo build --release`, not from Nix, so a `git pull` and a
# rebuild move them; Nix only supplies Postgres, Caddy and cloudflared.
#
# Reach it at https://mini.<tailnet>:8443 (tailnet only), and publicly at
# robopoker.io once a Cloudflare Tunnel token is in ~/Code/rbp/.local/secrets.
# Logs: ~/Library/Logs/rbp-*.log, plus the trainer's own in ~/Code/rbp/.local/logs.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homestead;
  rbp = cfg.robopoker;
  repo = "${cfg.home}/Code/rbp";
  local = "${repo}/.local";
  bin = "${repo}/target/release";
  secrets = "${local}/secrets";
  logs = "${cfg.home}/Library/Logs";
  tailscale = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";
  postgres = pkgs.postgresql_16;
  db = "postgresql://postgres@localhost:5433/rbp";
  path = lib.concatStringsSep ":" [
    "/etc/profiles/per-user/${cfg.user}/bin"
    "/run/current-system/sw/bin"
    "/usr/bin"
    "/bin"
    "/usr/sbin"
    "/sbin"
  ];
  named = name: text: lib.getExe (pkgs.writeShellScriptBin name text);
  log = name: {
    StandardOutPath = "${logs}/${name}.log";
    StandardErrorPath = "${logs}/${name}.log";
  };
  awaitDatabase = ''
    until ${lib.getExe' postgres "pg_isready"} -q -h localhost -p 5433 -U postgres; do sleep 2; done
  '';
  awaitBackend = ''
    until ${lib.getExe pkgs.curl} -fsS -o /dev/null http://127.0.0.1:8888/health; do sleep 10; done
  '';

  # The paths robopoker.io sent to the backend under CloudFront; everything else
  # is the single-page app.
  site = pkgs.writeText "Caddyfile" ''
    {
      admin off
      auto_https off
    }
    http://:8080 {
      bind 127.0.0.1
      @api path /topology/* /strategy/* /gameplay/* /training/* /litmus/* /auth/* /room/* /health
      handle @api {
        reverse_proxy 127.0.0.1:8888
      }
      handle {
        root * ${repo}/dist
        try_files {path} /index.html
        file_server
      }
    }
  '';
in
{
  options.homestead.profiles.robopoker.enable =
    lib.mkEnableOption "robopoker's database, trainer, backend and site";

  options.homestead.robopoker = {
    regime = lib.mkOption {
      type = lib.types.str;
      default = "pluribus";
      description = "The blueprint the backend and Chipzen bot serve (`--regime`).";
    };
    lookback = lib.mkOption {
      type = lib.types.str;
      default = "summary";
      description = "The blueprint's `--lookback`.";
    };
    version = lib.mkOption {
      type = lib.types.str;
      default = "v1";
      description = "The blueprint's `--version`.";
    };
    train = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Run the MCCFR trainer, which keeps updating the blueprint the backend serves.";
    };
  };

  config = lib.mkIf cfg.profiles.robopoker.enable {
    environment.systemPackages = [
      postgres
      pkgs.cloudflared
    ];

    # The data directory came from the laptop's Homebrew Postgres 16; its
    # postgresql.conf sets port 5433 on localhost. launchd stops jobs with
    # SIGTERM, which Postgres treats as a smart shutdown that waits on every
    # client, so it gets SIGINT (fast shutdown) instead.
    launchd.user.agents.rbp-postgres.serviceConfig = {
      ProgramArguments = [
        (named "rbp-postgres" ''
          ${lib.getExe' postgres "postgres"} -D ${local}/postgres -k /tmp &
          pid=$!
          trap 'kill -INT $pid' TERM INT
          wait $pid
          wait $pid
        '')
      ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 300;
    }
    // log "rbp-postgres";

    # `local.sh resume` carries on the recorded run (.local/state) and exits 0
    # when stopped with `./scripts/run/local.sh stop`, so only a failure restarts
    # it. SIGTERM makes the trainer flush the blueprint first, which takes minutes.
    # Off unless `homestead.robopoker.train` is set.
    launchd.user.agents.rbp-trainer = lib.mkIf rbp.train {
      serviceConfig = {
        ProgramArguments = [
          (named "rbp-trainer" ''
            ${awaitDatabase}
            exec /bin/bash ${repo}/scripts/run/local.sh resume
          '')
        ];
        WorkingDirectory = repo;
        EnvironmentVariables.PATH = path;
        RunAtLoad = true;
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 300;
        ExitTimeOut = 900;
        ProcessType = "Standard";
      }
      // log "rbp-trainer";
    };

    launchd.user.agents.rbp-backend.serviceConfig = {
      ProgramArguments = [
        (named "rbp-backend" ''
          ${awaitDatabase}
          exec ${bin}/backend --regime ${rbp.regime} --lookback ${rbp.lookback} --version ${rbp.version}
        '')
      ];
      EnvironmentVariables = {
        BIND_ADDR = "127.0.0.1:8888";
        DB_URL = db;
        RUST_LOG = "info";
        OTEL_SERVICE_NAME = "rbp-analyze";
      };
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Standard";
    }
    // log "rbp-backend";

    # The backend reads the blueprint into memory at boot. Restarting it daily
    # picks up the trainer's latest save; it hydrates for a few minutes.
    launchd.user.agents.rbp-backend-roll.serviceConfig = {
      ProgramArguments = [
        (named "rbp-backend-roll" ''exec /bin/launchctl kickstart -k "gui/$(id -u)/org.nixos.rbp-backend"'')
      ];
      StartCalendarInterval = [
        {
          Hour = 5;
          Minute = 0;
        }
      ];
    }
    // log "rbp-backend";

    # Serves `trunk build --release`'s dist/ and proxies the API paths.
    launchd.user.agents.rbp-site.serviceConfig = {
      ProgramArguments = [
        (named "rbp-site" "exec ${lib.getExe pkgs.caddy} run --adapter caddyfile --config ${site}")
      ];
      RunAtLoad = true;
      KeepAlive = true;
    }
    // log "rbp-site";

    # robopoker.io through a Cloudflare Tunnel, routed to http://localhost:8080 in
    # the Cloudflare dashboard. Idle until the tunnel's token is saved.
    launchd.user.agents.rbp-tunnel.serviceConfig = {
      ProgramArguments = [
        (named "rbp-tunnel" ''
          token=${secrets}/cloudflared.token
          [ -s "$token" ] || { echo "$(date): no tunnel token at $token"; exit 0; }
          exec ${lib.getExe pkgs.cloudflared} tunnel --no-autoupdate run --token-file "$token"
        '')
      ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 60;
    }
    // log "rbp-tunnel";

    # The Chipzen tournament bot: holds the chipzen.ai lobby socket and asks the
    # local backend for each decision. Its bot id and token live in chipzen.env.
    launchd.user.agents.rbp-chipzen.serviceConfig = {
      ProgramArguments = [
        (named "rbp-chipzen" ''
          env=${secrets}/chipzen.env
          [ -s "$env" ] || { echo "$(date): no credentials at $env"; exit 0; }
          set -a
          . "$env"
          set +a
          ${awaitBackend}
          exec ${bin}/chipzen
        '')
      ];
      EnvironmentVariables = {
        CHIPZEN_HOST = "wss://chipzen.ai";
        CHIPZEN_DECIDER = "http";
        CHIPZEN_API = "http://127.0.0.1:8888";
        RUST_LOG = "info";
      };
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 60;
    }
    // log "rbp-chipzen";

    # Nightly dump of everything but the isomorphism tables (static, ~20 GB, and
    # rebuilt by clustering) and scratch backups; keeps a week.
    launchd.user.agents.rbp-dump.serviceConfig = {
      ProgramArguments = [
        (named "rbp-dump" ''
          set -euo pipefail
          dir=${cfg.home}/Backups/rbp/nightly
          mkdir -p "$dir"
          out="$dir/rbp-$(date +%F).dump"
          ${lib.getExe' postgres "pg_dump"} -h localhost -p 5433 -U postgres -Fc -Z 6 \
            -T 'isomorphism_*' -T 'backup_*' -f "$out.partial" rbp
          mv "$out.partial" "$out"
          ls -1t "$dir"/rbp-*.dump | tail -n +8 | xargs rm -f
          echo "$(date): $out"
        '')
      ];
      StartCalendarInterval = [
        {
          Hour = 4;
          Minute = 0;
        }
      ];
    }
    // log "rbp-dump";

    # The site on the tailnet, before (and alongside) the public tunnel.
    system.activationScripts.postActivation.text = lib.mkAfter ''
      if [ "$(sudo -u ${cfg.user} ${lib.getExe' pkgs.coreutils "timeout"} 20 ${tailscale} status --json 2>/dev/null \
          | ${lib.getExe pkgs.jq} -r '.MagicDNSSuffix // ""' || true)" = ${lib.escapeShellArg cfg.tailnet} ]; then
        sudo -u ${cfg.user} ${lib.getExe' pkgs.coreutils "timeout"} 20 ${tailscale} serve --bg --https=8443 http://127.0.0.1:8080 >/dev/null \
          || echo "tailscale serve failed for robopoker" >&2
      fi
    '';
  };
}
