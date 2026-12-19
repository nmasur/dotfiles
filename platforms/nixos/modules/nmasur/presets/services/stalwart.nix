# Stalwart is a self-hosted email service, but in my case I want to use it as a
# vCard contacts database server and ignore the email component.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.nmasur.settings) hostnames;
  cfg = config.nmasur.presets.services.stalwart;
in

{

  options.nmasur.presets.services.stalwart = {
    enable = lib.mkEnableOption "Stalwart mail and contacts server";
    port = lib.mkOption {
      type = lib.types.port;
      description = "Port to use for the localhost";
      default = 7982;
    };
  };

  config = lib.mkIf cfg.enable {

    services.stalwart = {
      enable = true;
      # Avoid the `pkgs.stalwart` warnAlias while `services.stalwart` still
      # requires 0.15.x (`webadmin` was replaced by `webui` in 0.16+). Fall back
      # to `pkgs.stalwart` once nixpkgs restores a real by-name `stalwart` package.
      package =
        if pkgs ? stalwart_0_15 && !(builtins.pathExists (pkgs.path + "/pkgs/by-name/st/stalwart")) then
          pkgs.stalwart_0_15
        else
          pkgs.stalwart;
      settings = {
        server.listener.http = {
          bind = [ "127.0.0.1:${builtins.toString cfg.port}" ];
          protocol = "http";
        };
        authentication.fallback-admin = {
          user = "admin";
          secret = "$6$W/zXJP0xtZSUQqIe$DedCz9ncAn8mtfQVCg8Fzguuz.x8u1dfVU/d7wKyc6ujLuY4WCdtY0OeYwpv8huJfKAgBKE3go2MTrT99ID7I1";
        };
      };
    };
    services.stalwart.stateVersion = config.system.stateVersion;

    # Configure Cloudflare DNS to point to this machine
    services.cloudflare-dyndns.domains = [ hostnames.contacts ];

    # Allow web traffic to Caddy
    nmasur.presets.services.caddy.routes = [
      {
        match = [ { host = [ hostnames.contacts ]; } ];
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
  };
}
