# Delivr is a self-hosted webmail client (Delivr Web + Delivr API) that
# connects directly to external IMAP/SMTP servers without storing mail locally.
#
# Both services run natively via Bun without Docker, exposed on a single domain
# (`mail.<baseName>`) with `/api/*` stripped and proxied to Delivr API and all
# other traffic proxied to Delivr Web.

{
  config,
  pkgs,
  lib,
  ...
}:

let
  inherit (config.nmasur.settings) hostnames;
  cfg = config.nmasur.presets.services.delivr;
  dataDir = "/var/lib/delivr";
in

{
  options.nmasur.presets.services.delivr = {
    enable = lib.mkEnableOption "Delivr webmail service";
    apiPort = lib.mkOption {
      type = lib.types.port;
      description = "Port for the Delivr API backend";
      default = 14123;
    };
    webPort = lib.mkOption {
      type = lib.types.port;
      description = "Port for the Delivr Web frontend";
      default = 14128;
    };
    enableSignup = lib.mkOption {
      type = lib.types.bool;
      description = "Allow self-service user registration";
      default = false;
    };
    maxAttachmentSizeMb = lib.mkOption {
      type = lib.types.int;
      description = "Maximum combined attachment size per composed mail in MB";
      default = 25;
    };
  };

  config = lib.mkIf cfg.enable {

    users.groups.delivr = { };
    users.users.delivr = {
      isSystemUser = true;
      group = "delivr";
      home = dataDir;
    };

    secrets.delivr-encryption-key = {
      source = ./delivr-encryption-key.age;
      dest = "${config.secretsDirectory}/delivr-encryption-key";
      owner = "delivr";
      group = "delivr";
      permissions = "0400";
      prefix = "DLA_ENCRYPTION_KEY=";
    };
    systemd.services.delivr-encryption-key-secret = {
      requiredBy = [ "delivr-api.service" ];
      before = [ "delivr-api.service" ];
    };

    systemd.services.delivr-api = {
      description = "Delivr Webmail API";
      after = [
        "network-online.target"
        "delivr-encryption-key-secret.service"
      ];
      wants = [ "network-online.target" ];
      requires = [ "delivr-encryption-key-secret.service" ];
      wantedBy = [ "multi-user.target" ];

      environment = {
        DLA_LOG_LEVEL = "info";
        DLA_APP_URL = "https://${hostnames.webmail}";
        DLA_API_HOST = "127.0.0.1";
        DLA_API_PORT = builtins.toString cfg.apiPort;
        # Single-domain layout serves the API under /api, where Scalar docs cannot load at root
        DLA_DISABLE_DOCS = "true";
        DLA_DB_CONNECTION_URL = "${dataDir}/data/db.sqlite";
        DLA_DB_AUTO_MIGRATE = "true";
        DLA_LOG_DIR = "${dataDir}/data/logs";
        DLA_CONFIG_BASE_DIR = "${dataDir}/config";
        DLA_MAX_ATTACHMENT_SIZE_MB = builtins.toString cfg.maxAttachmentSizeMb;
      };

      serviceConfig = {
        Type = "simple";
        User = "delivr";
        Group = "delivr";
        StateDirectory = "delivr";
        StateDirectoryMode = "0750";
        WorkingDirectory = dataDir;
        EnvironmentFile = [ config.secrets.delivr-encryption-key.dest ];
        ExecStart = lib.getExe pkgs.nmasur.delivr-api;
        Restart = "on-failure";
        RestartSec = 5;

        # Hardening
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ReadWritePaths = [ dataDir ];
      };
    };

    systemd.services.delivr-web = {
      description = "Delivr Webmail Client";
      after = [
        "network-online.target"
        "delivr-api.service"
      ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];

      environment = {
        DELIVR_API_URL = "https://${hostnames.webmail}/api/v1";
        DELIVR_APP_URL = "https://${hostnames.webmail}";
        DELIVR_ENABLE_SIGNUP = lib.boolToString cfg.enableSignup;
        NITRO_HOST = "127.0.0.1";
        NITRO_PORT = builtins.toString cfg.webPort;
      };

      serviceConfig = {
        Type = "simple";
        User = "delivr";
        Group = "delivr";
        ExecStart = lib.getExe pkgs.nmasur.delivr-web;
        Restart = "on-failure";
        RestartSec = 5;

        # Hardening
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
      };
    };

    # Expose Delivr on a single domain: /api/* -> API (prefix stripped), /* -> Web
    nmasur.presets.services.caddy.routes = [
      {
        match = [ { host = [ hostnames.webmail ]; } ];
        handle = [
          {
            handler = "subroute";
            routes = [
              {
                match = [ { path = [ "/api/*" ]; } ];
                terminal = true;
                handle = [
                  {
                    handler = "rewrite";
                    strip_path_prefix = "/api";
                  }
                  {
                    handler = "request_body";
                    max_size = (cfg.maxAttachmentSizeMb + 25) * 1024 * 1024;
                  }
                  {
                    handler = "reverse_proxy";
                    upstreams = [ { dial = "127.0.0.1:${builtins.toString cfg.apiPort}"; } ];
                  }
                ];
              }
              {
                handle = [
                  {
                    handler = "encode";
                    encodings = {
                      gzip = { };
                      zstd = { };
                    };
                    prefer = [
                      "zstd"
                      "gzip"
                    ];
                  }
                  {
                    handler = "reverse_proxy";
                    upstreams = [ { dial = "127.0.0.1:${builtins.toString cfg.webPort}"; } ];
                  }
                ];
              }
            ];
          }
        ];
      }
    ];

    # Configure Cloudflare DNS to point to this machine
    services.cloudflare-dyndns.domains = [ hostnames.webmail ];

    # Back up the SQLite database and config (Delivr never stores mail locally)
    services.restic.backups.default.paths = [ dataDir ];

  };
}
