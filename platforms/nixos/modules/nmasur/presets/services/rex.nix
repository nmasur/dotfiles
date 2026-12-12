{
  config,
  pkgs,
  lib,
  ...
}:

let
  inherit (config.nmasur.settings) username;
  cfg = config.nmasur.presets.services.rex;
in

{
  options.nmasur.presets.services.rex = {
    enable = lib.mkEnableOption "Rex terminal multiplexer server";
  };

  config = lib.mkIf cfg.enable {
    services.rex = {
      enable = true;
    };

    users.users = {
      ${username}.extraGroups = [ "rex" ];
      # The shared server spawns terminals using the rex service user's login
      # shell, which defaults to nologin for NixOS system users unless set.
      rex = lib.mkIf (config.services.rex.user == "rex") {
        shell = if config.programs.fish.enable then pkgs.fish else pkgs.bash;
      };
    };
  };
}
