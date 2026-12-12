{
  config,
  lib,
  ...
}:

let
  cfg = config.nmasur.presets.programs.rex;
in

{

  options.nmasur.presets.programs.rex.enable = lib.mkEnableOption "Rex terminal multiplexer client";

  # Only programs.rex here: on macOS the Rex app runs the server, and
  # services.rex fails the build on Darwin. The home-manager module itself is
  # imported in lib/default.nix.
  config = lib.mkIf cfg.enable {
    programs.rex = {
      enable = true;
      # The module can only install the SSH guard via programs.ssh, which would
      # take over the hand-written ~/.ssh/config. Run `rex terminfo setup`
      # once instead to add the guard to it.
      sshGuard = false;
    };
  };
}
