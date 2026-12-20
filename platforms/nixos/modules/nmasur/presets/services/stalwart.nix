# Stalwart is a self-hosted email service, but in my case I want to use it as a
# vCard contacts database server and ignore the email component.
#
# Nixpkgs's built-in `services.stalwart` module still targets Stalwart 0.15.x
# (TOML config + `webadmin`). Stalwart 0.16+ and 1.x replaced TOML files with a
# minimal `config.json` datastore pointer and JMAP-managed settings (`webui` +
# `stalwart-cli apply`). This module runs `pkgs.stalwart_1` directly, performs
# an automated offline migration from an existing `/var/lib/stalwart-mail/db`
# (0.15.5 -> 0.16.27 -> 1.2.x via `migrate_v016` and `stalwart-migrate`), and
# adds a Caddy 308 redirect for legacy bare-username DAV paths.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.nmasur.settings) hostnames;
  cfg = config.nmasur.presets.services.stalwart;

  stalwartPkg = pkgs.stalwart_1;
  stalwartUser = "stalwart-mail";
  stalwartGroup = "stalwart-mail";
  legacyDataDir = "/var/lib/stalwart-mail";
  dataDir = "/var/lib/stalwart";
  runtimeDir = "/run/stalwart";
  cacheDir = "/var/cache/stalwart";

  reconciledMarker = "${dataDir}/.reconciled-v1-port-${builtins.toString cfg.port}";

  configFile = pkgs.writeText "stalwart-config.json" (
    builtins.toJSON {
      "@type" = "RocksDb";
      path = "${dataDir}/db";
    }
  );

  linkResourcesScript = pkgs.writeShellScript "stalwart-link-resources" ''
    set -euo pipefail
    RuntimeDir="''${STALWART_RUNTIME_DIR:-${runtimeDir}}"
    ln -sfn ${stalwartPkg.webui}/webui.zip "$RuntimeDir/webui.zip"
    ln -sfn ${stalwartPkg.spam-filter}/spam-filter-rules.json.gz "$RuntimeDir/spam-filter-rules.json.gz"
  '';

  setupScript =
    pkgs.writers.writePython3 "stalwart-v1-setup"
      {
        flakeIgnore = [ "E501" ];
      }
      ''
        import glob
        import json
        import os
        import secrets
        import shutil
        import signal
        import socket
        import subprocess
        import time

        V015_BIN = "${lib.getExe pkgs.stalwart_0_15}"
        V016_BIN = "${lib.getExe pkgs.stalwart_0_16}"
        MIGRATE_V016_BIN = "${pkgs.stalwart_0_16}/bin/migrate_v016"
        MIGRATE_V1_BIN = "${lib.getExe pkgs.stalwart-migrate}"
        V1_BIN = "${lib.getExe stalwartPkg}"
        CLI_BIN = "${lib.getExe pkgs.stalwart-cli}"
        MKPASSWD_BIN = "${lib.getExe pkgs.mkpasswd}"

        CONTACTS_HOST = "${hostnames.contacts}"
        MAIL_DOMAIN = "${hostnames.mail}"
        LISTEN_PORT = ${builtins.toString cfg.port}
        ADMIN_HASH = ${builtins.toJSON cfg.adminSecretHash}

        LEGACY_DIR = os.environ.get("STALWART_LEGACY_DIR", "${legacyDataDir}")
        DATA_DIR = os.environ.get("STALWART_DATA_DIR", "${dataDir}")
        RUNTIME_DIR = os.environ.get("STALWART_RUNTIME_DIR", "${runtimeDir}")
        CACHE_DIR = os.environ.get("STALWART_CACHE_DIR", "${cacheDir}")


        def pick_free_port():
            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
                s.bind(("127.0.0.1", 0))
                return s.getsockname()[1]


        def stop_proc(proc):
            if proc.poll() is not None:
                return
            proc.send_signal(signal.SIGINT)
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=10)


        def wait_for_cli(env, log_path, proc, timeout_sec=60):
            deadline = time.monotonic() + timeout_sec
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    log_txt = open(log_path).read() if os.path.exists(log_path) else ""
                    raise RuntimeError(
                        f"Stalwart exited prematurely ({proc.returncode}):\n{log_txt}"
                    )
                res = subprocess.run(
                    [CLI_BIN, "get", "SystemSettings", "--json"],
                    env=env,
                    text=True,
                    capture_output=True,
                )
                if res.returncode == 0:
                    return
                time.sleep(0.5)
            log_txt = open(log_path).read() if os.path.exists(log_path) else ""
            raise RuntimeError(f"Timed out waiting for Stalwart CLI readiness:\n{log_txt}")


        def parse_json_lines(output):
            items = []
            for line in output.splitlines():
                line = line.strip()
                if line:
                    items.append(json.loads(line))
            return items


        def migrate_from_v015():
            migrated_marker = os.path.join(DATA_DIR, ".migrated-v1")
            legacy_db = os.path.join(LEGACY_DIR, "db")
            if os.path.exists(migrated_marker):
                return
            if not os.path.isdir(legacy_db) or not os.listdir(legacy_db):
                print("No legacy Stalwart v0.15 database found; skipping v0.15 migration.")
                return

            print(f"Migrating legacy Stalwart v0.15 database from {legacy_db} to {DATA_DIR}/db...")
            backup_db = os.path.join(DATA_DIR, "v015-backup-db")
            if not os.path.exists(backup_db):
                shutil.copytree(legacy_db, backup_db)

            v016_dir = os.path.join(DATA_DIR, "v016-staging")
            state_dir = os.path.join(DATA_DIR, "migrate-state")
            target_db = os.path.join(DATA_DIR, "db")
            for path in (v016_dir, state_dir, target_db):
                shutil.rmtree(path, ignore_errors=True)

            os.makedirs(v016_dir, mode=0o700, exist_ok=True)
            shutil.copytree(legacy_db, os.path.join(v016_dir, "db"))

            # Step 1: Dump settings and principals from staging copy using Stalwart 0.15.5
            v015_port = pick_free_port()
            temp_pw = secrets.token_urlsafe(24)
            temp_hash = subprocess.check_output(
                [MKPASSWD_BIN, "-m", "sha-512", temp_pw],
                text=True,
            ).strip()
            v015_toml = os.path.join(v016_dir, "v015.toml")
            v016_db_path = os.path.join(v016_dir, "db")
            with open(v015_toml, "w") as f:
                f.write(
                    f'[authentication.fallback-admin]\nuser = "mig_admin"\nsecret = "{temp_hash}"\n'
                    f'[directory.internal]\nstore = "db"\ntype = "internal"\n'
                    f'[server.listener.http]\nbind = ["127.0.0.1:{v015_port}"]\nprotocol = "http"\n'
                    f'[storage]\nblob = "db"\ndata = "db"\ndirectory = "internal"\n'
                    f'fts = "db"\nlookup = "db"\n'
                    f'[store.db]\ncompression = "lz4"\npath = "{v016_db_path}"\ntype = "rocksdb"\n'
                    f'[tracer.stdout]\nansi = false\nenable = true\nlevel = "info"\ntype = "stdout"\n'
                )

            v015_log = os.path.join(v016_dir, "v015.log")
            settings_json = os.path.join(v016_dir, "settings.json")
            principals_json = os.path.join(v016_dir, "principals.json")
            v016_cfg = os.path.join(v016_dir, "config.json")
            export_json = os.path.join(v016_dir, "export.json")

            proc = subprocess.Popen(
                [V015_BIN, f"--config={v015_toml}"],
                stdout=open(v015_log, "w"),
                stderr=subprocess.STDOUT,
            )
            try:
                deadline = time.monotonic() + 60
                while time.monotonic() < deadline:
                    if proc.poll() is not None:
                        raise RuntimeError(open(v015_log).read())
                    if os.path.exists(v015_log) and "Network listener started" in open(v015_log).read():
                        break
                    time.sleep(0.5)
                subprocess.check_call(
                    [
                        MIGRATE_V016_BIN,
                        "dump",
                        "--url",
                        f"http://127.0.0.1:{v015_port}",
                        "--username",
                        "mig_admin",
                        "--password",
                        temp_pw,
                        "--settings",
                        settings_json,
                        "--principals",
                        principals_json,
                    ],
                    cwd=v016_dir,
                )
            finally:
                stop_proc(proc)

            subprocess.check_call(
                [
                    MIGRATE_V016_BIN,
                    "convert",
                    "--settings",
                    settings_json,
                    "--principals",
                    principals_json,
                    "--config",
                    v016_cfg,
                    "--output",
                    export_json,
                    "--patch-paths",
                    f"{legacy_db}={v016_db_path}",
                ],
                cwd=v016_dir,
            )

            patched_lines = []
            with open(export_json) as f:
                for line in f:
                    if not line.strip():
                        continue
                    obj = json.loads(line)
                    if obj.get("object") == "SystemSettings" and not obj["value"].get("defaultHostname"):
                        obj["value"]["defaultHostname"] = CONTACTS_HOST
                    patched_lines.append(json.dumps(obj))
            with open(export_json, "w") as f:
                f.write("\n".join(patched_lines) + "\n")

            # Step 2: Upgrade staging store to v0.16.27 in recovery mode and apply export.json
            v016_port = pick_free_port()
            rec_pw = secrets.token_urlsafe(24)
            v016_env = dict(
                os.environ,
                STALWART_RECOVERY_MODE="1",
                STALWART_RECOVERY_MODE_BIND="127.0.0.1",
                STALWART_RECOVERY_MODE_PORT=str(v016_port),
                STALWART_RECOVERY_ADMIN=f"admin:{rec_pw}",
                STALWART_URL=f"http://127.0.0.1:{v016_port}",
                STALWART_USER="admin",
                STALWART_PASSWORD=rec_pw,
                HOME=v016_dir,
            )
            v016_log = os.path.join(v016_dir, "v016.log")
            proc = subprocess.Popen(
                [V016_BIN, f"--config={v016_cfg}"],
                env=v016_env,
                stdout=open(v016_log, "w"),
                stderr=subprocess.STDOUT,
            )
            try:
                wait_for_cli(v016_env, v016_log, proc)
                subprocess.check_call([CLI_BIN, "apply", "--file", export_json], env=v016_env)
            finally:
                stop_proc(proc)

            # Step 3: Migrate v0.16.27 store to v1 store with full verification
            os.makedirs(target_db, mode=0o700, exist_ok=True)
            os.makedirs(state_dir, mode=0o700, exist_ok=True)
            target_cfg = os.path.join(state_dir, "target-v1.json")
            with open(target_cfg, "w") as f:
                json.dump({"@type": "RocksDb", "path": target_db}, f)

            with open(os.path.join(state_dir, "answers.toml"), "w") as f:
                f.write(
                    'version = 1\n'
                    '[global.blob_store]\nmode = "reuse"\n'
                    '[global.categories]\n'
                    'include = ["settings", "principals", "mail", "calendars", "contacts", '
                    '"files", "sieve", "identities", "push_subscriptions", "spam_samples", '
                    '"reports", "archive", "spam_model", "queue", "tasks", "telemetry"]\n'
                    '[global.changed_defaults]\npolicy = "recommended"\noverrides = {}\n'
                    '[global.encryption_at_rest]\nheader_protection = "noConfidentiality"\n'
                    '[global.oauth_client_scopes]\nscopes = "interoperable"\n'
                    '[global.enterprise_on_oss]\naction = "drop"\n'
                )

            subprocess.check_call(
                [
                    MIGRATE_V1_BIN,
                    "prepare",
                    "--non-interactive",
                    "--source",
                    v016_cfg,
                    "--state",
                    state_dir,
                ]
            )
            subprocess.check_call(
                [
                    MIGRATE_V1_BIN,
                    "run",
                    "--final",
                    "--yes",
                    "--verify-full",
                    "--source",
                    v016_cfg,
                    "--target",
                    target_cfg,
                    "--state",
                    state_dir,
                ]
            )

            shutil.rmtree(v016_dir, ignore_errors=True)
            with open(migrated_marker, "w") as f:
                f.write("ok\n")
            print("Stalwart v0.15 -> v1 migration completed and verified.")


        def reconcile_v1():
            target_db = os.path.join(DATA_DIR, "db")
            os.makedirs(target_db, mode=0o700, exist_ok=True)
            os.makedirs(CACHE_DIR, mode=0o700, exist_ok=True)

            work_dir = os.path.join(DATA_DIR, "reconcile-tmp")
            shutil.rmtree(work_dir, ignore_errors=True)
            os.makedirs(work_dir, mode=0o700, exist_ok=True)

            v1_cfg = os.path.join(work_dir, "config.json")
            with open(v1_cfg, "w") as f:
                json.dump({"@type": "RocksDb", "path": target_db}, f)

            rec_port = pick_free_port()
            rec_pw = secrets.token_urlsafe(24)
            env = dict(
                os.environ,
                STALWART_RECOVERY_MODE="1",
                STALWART_RECOVERY_MODE_BIND="127.0.0.1",
                STALWART_RECOVERY_MODE_PORT=str(rec_port),
                STALWART_RECOVERY_ADMIN=f"admin:{rec_pw}",
                STALWART_PUBLIC_URL=f"https://{CONTACTS_HOST}",
                STALWART_HOSTNAME=CONTACTS_HOST,
                STALWART_URL=f"http://127.0.0.1:{rec_port}",
                STALWART_USER="admin",
                STALWART_PASSWORD=rec_pw,
                HOME=work_dir,
            )
            v1_log = os.path.join(work_dir, "v1-reconcile.log")
            proc = subprocess.Popen(
                [V1_BIN, f"--config={v1_cfg}"],
                env=env,
                stdout=open(v1_log, "w"),
                stderr=subprocess.STDOUT,
            )
            try:
                wait_for_cli(env, v1_log, proc)

                domains = parse_json_lines(
                    subprocess.check_output([CLI_BIN, "query", "Domain", "--json"], env=env, text=True)
                )
                plan = []
                domain_ref = None
                domain_name = MAIL_DOMAIN
                for d in domains:
                    if d.get("name") == MAIL_DOMAIN:
                        domain_ref = d["id"]
                        break
                if domain_ref is None and domains:
                    domain_ref = domains[0]["id"]
                    domain_name = domains[0]["name"]
                if domain_ref is None:
                    plan.append(
                        {"@type": "create", "object": "Domain", "value": {"dom-default": {"name": MAIL_DOMAIN}}}
                    )
                    domain_ref = "#dom-default"

                plan.append(
                    {
                        "@type": "update",
                        "object": "SystemSettings",
                        "value": {"defaultHostname": CONTACTS_HOST, "defaultDomainId": domain_ref},
                    }
                )

                listeners = parse_json_lines(
                    subprocess.check_output(
                        [CLI_BIN, "query", "NetworkListener", "--json"], env=env, text=True
                    )
                )
                http_listener_id = None
                for listener in listeners:
                    if listener.get("name") == "http":
                        http_listener_id = listener["id"]
                    else:
                        subprocess.check_call(
                            [CLI_BIN, "delete", "NetworkListener", listener["id"]], env=env
                        )

                listener_spec = {
                    "bind": {f"127.0.0.1:{LISTEN_PORT}": True},
                    "protocol": "http",
                    "useTls": False,
                    "implicitTls": False,
                }
                if http_listener_id is not None:
                    plan.append(
                        {
                            "@type": "update",
                            "object": "NetworkListener",
                            "id": http_listener_id,
                            "value": listener_spec,
                        }
                    )
                else:
                    plan.append(
                        {
                            "@type": "create",
                            "object": "NetworkListener",
                            "value": {"nl-http": dict(name="http", **listener_spec)},
                        }
                    )

                tracers = parse_json_lines(
                    subprocess.check_output([CLI_BIN, "query", "Tracer", "--json"], env=env, text=True)
                )
                if not tracers:
                    plan.append(
                        {
                            "@type": "create",
                            "object": "Tracer",
                            "value": {
                                "tr-stdout": {
                                    "@type": "Stdout",
                                    "enable": True,
                                    "ansi": False,
                                    "level": "info",
                                }
                            },
                        }
                    )

                apps = parse_json_lines(
                    subprocess.check_output([CLI_BIN, "query", "Application", "--json"], env=env, text=True)
                )
                webui_spec = {
                    "enable": True,
                    "resourceUrl": f"file://{RUNTIME_DIR}/webui.zip",
                    "unpackDirectory": CACHE_DIR,
                    "autoUpdateInterval": 3600000,
                }
                if apps:
                    plan.append(
                        {"@type": "update", "object": "Application", "id": apps[0]["id"], "value": webui_spec}
                    )
                else:
                    plan.append(
                        {
                            "@type": "create",
                            "object": "Application",
                            "value": {
                                "app-webui": dict(
                                    description="Stalwart Web Interface",
                                    urlPrefix={"/admin": True, "/account": True},
                                    **webui_spec,
                                )
                            },
                        }
                    )

                plan.append(
                    {
                        "@type": "update",
                        "object": "SpamSettings",
                        "value": {"spamFilterRulesUrl": f"file://{RUNTIME_DIR}/spam-filter-rules.json.gz"},
                    }
                )

                accounts = parse_json_lines(
                    subprocess.check_output([CLI_BIN, "query", "Account", "--json"], env=env, text=True)
                )
                admin_email = f"admin@{domain_name}".lower()
                has_admin = any((a.get("emailAddress") or "").lower() == admin_email for a in accounts)
                if not has_admin:
                    plan.append(
                        {
                            "@type": "create",
                            "object": "Account",
                            "value": {
                                "acc-admin": {
                                    "@type": "User",
                                    "name": "admin",
                                    "domainId": domain_ref,
                                    "roles": {"@type": "Admin"},
                                    "credentials": {"0": {"@type": "Password", "secret": ADMIN_HASH}},
                                }
                            },
                        }
                    )

                plan_file = os.path.join(work_dir, "reconcile-plan.json")
                with open(plan_file, "w") as f:
                    for op in plan:
                        f.write(json.dumps(op) + "\n")
                subprocess.check_call([CLI_BIN, "apply", "--file", plan_file], env=env)
            finally:
                stop_proc(proc)
                shutil.rmtree(work_dir, ignore_errors=True)

            for old_marker in glob.glob(os.path.join(DATA_DIR, ".reconciled-v1-port-*")):
                os.remove(old_marker)
            marker = os.path.join(DATA_DIR, f".reconciled-v1-port-{LISTEN_PORT}")
            with open(marker, "w") as f:
                f.write("ok\n")
            print(f"Stalwart v1 settings reconciled (port {LISTEN_PORT}).")


        if __name__ == "__main__":
            os.makedirs(DATA_DIR, mode=0o700, exist_ok=True)
            migrate_from_v015()
            reconcile_v1()
      '';

  commonHardening = {
    UMask = "0077";
    NoNewPrivileges = true;
    LockPersonality = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProcSubset = "pid";
    ProtectClock = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectHostname = true;
    ProtectKernelLogs = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;
    ProtectProc = "invisible";
    ProtectSystem = "strict";
    RestrictAddressFamilies = [
      "AF_UNIX"
      "AF_INET"
      "AF_INET6"
      "AF_NETLINK"
    ];
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
    SystemCallFilter = [
      "@system-service"
      "~@privileged"
    ];
    SystemCallErrorNumber = "EPERM";
  };
in

{

  options.nmasur.presets.services.stalwart = {
    enable = lib.mkEnableOption "Stalwart mail and contacts server";
    port = lib.mkOption {
      type = lib.types.port;
      description = "Port to use for the localhost HTTP listener";
      default = 7982;
    };
    adminSecretHash = lib.mkOption {
      type = lib.types.str;
      description = "Password hash for the initial admin@<mail-domain> account";
      default = "$6$W/zXJP0xtZSUQqIe$DedCz9ncAn8mtfQVCg8Fzguuz.x8u1dfVU/d7wKyc6ujLuY4WCdtY0OeYwpv8huJfKAgBKE3go2MTrT99ID7I1";
    };
  };

  config = lib.mkIf cfg.enable {

    users.groups.${stalwartGroup} = { };
    users.users.${stalwartUser} = {
      isSystemUser = true;
      group = stalwartGroup;
    };

    environment.systemPackages = [
      stalwartPkg
      pkgs.stalwart-cli
    ];

    systemd.tmpfiles.rules = [
      "d '${dataDir}' 0750 '${stalwartUser}' '${stalwartGroup}' - -"
      "R '/var/lib/stalwart-dryrun' - - - - -"
    ];

    systemd.services.stalwart-setup = {
      description = "Migrate and reconcile Stalwart v1 datastore";
      before = [ "stalwart.service" ];
      requiredBy = [ "stalwart.service" ];
      after = [
        "local-fs.target"
        "network-online.target"
      ];
      wants = [ "network-online.target" ];
      unitConfig.ConditionPathExists = "!${reconciledMarker}";
      serviceConfig = commonHardening // {
        Type = "oneshot";
        User = stalwartUser;
        Group = stalwartGroup;
        TimeoutStartSec = "15min";
        StateDirectory = "stalwart";
        CacheDirectory = "stalwart";
        RuntimeDirectory = "stalwart";
        RuntimeDirectoryPreserve = "yes";
        ReadWritePaths = [ dataDir ];
        ReadOnlyPaths = [ "-${legacyDataDir}" ];
        ExecStartPre = "${linkResourcesScript}";
        ExecStart = "${setupScript}";
      };
    };

    systemd.services.stalwart = {
      description = "Stalwart Server";
      wantedBy = [ "multi-user.target" ];
      requires = [ "stalwart-setup.service" ];
      after = [
        "local-fs.target"
        "network-online.target"
        "stalwart-setup.service"
      ];
      wants = [ "network-online.target" ];
      environment = {
        STALWART_HOSTNAME = hostnames.contacts;
        STALWART_PUBLIC_URL = "https://${hostnames.contacts}";
        STALWART_UPDATE_ROLE_PERMISSIONS = "true";
      };
      serviceConfig = commonHardening // {
        Type = "notify";
        User = stalwartUser;
        Group = stalwartGroup;
        LimitNOFILE = 65536;
        KillMode = "process";
        KillSignal = "SIGINT";
        Restart = "on-failure";
        RestartSec = 5;
        SyslogIdentifier = "stalwart";
        StateDirectory = "stalwart";
        CacheDirectory = "stalwart";
        RuntimeDirectory = "stalwart";
        RuntimeDirectoryPreserve = "yes";
        ReadWritePaths = [ dataDir ];
        ExecStartPre = "${linkResourcesScript}";
        ExecStart = "${lib.getExe stalwartPkg} --config=${configFile}";
        ExecReload = "${lib.getExe' pkgs.coreutils "kill"} -HUP $MAINPID";
      };
      unitConfig.ConditionPathExists = [ "${configFile}" ];
    };

    # Configure Cloudflare DNS to point to this machine
    services.cloudflare-dyndns.domains = [ hostnames.contacts ];

    # Allow web traffic to Caddy
    nmasur.presets.services.caddy.routes = [
      {
        match = [ { host = [ hostnames.contacts ]; } ];
        handle = [
          {
            handler = "subroute";
            routes = [
              # Stalwart 0.16+/1.x changed DAV account paths from bare usernames
              # (`/dav/card/<user>/...`) to URL-encoded email addresses
              # (`/dav/card/<user>%40<domain>/...`). Emit an RFC 7538 308 redirect
              # (preserving PROPFIND/REPORT/PUT methods and XML/vCard bodies) so
              # existing CardDAV/CalDAV/WebDAV clients keep syncing without
              # needing manual client reconfiguration.
              {
                match = [
                  {
                    path_regexp = {
                      name = "legacy_dav";
                      pattern = "^/dav/(card|cal|file|pal|itip)/([^/@%]+)(/.*)?$";
                    };
                  }
                ];
                handle = [
                  {
                    handler = "static_response";
                    status_code = 308;
                    headers = {
                      Location = [
                        "/dav/{http.regexp.legacy_dav.1}/{http.regexp.legacy_dav.2}%40${hostnames.mail}{http.regexp.legacy_dav.3}"
                      ];
                    };
                  }
                ];
              }
              {
                handle = [
                  {
                    handler = "reverse_proxy";
                    upstreams = [
                      { dial = "localhost:${builtins.toString cfg.port}"; }
                    ];
                  }
                ];
              }
            ];
          }
        ];
      }
    ];
  };
}
