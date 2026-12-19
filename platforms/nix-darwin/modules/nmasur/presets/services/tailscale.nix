{
  config,
  lib,
  ...
}:

let
  cfg = config.nmasur.presets.services.tailscale;
in

{

  options.nmasur.presets.services.tailscale.enable =
    lib.mkEnableOption "Tailscale client daemon (tailscaled, no GUI or system extension)";

  config = lib.mkIf cfg.enable {

    # Runs tailscaled as a launchd daemon with the nixpkgs CLI. The Homebrew
    # cask / App Store GUI app needs a network system extension, which managed
    # Macs often forbid (OSSystemExtensionErrorForbiddenBySystemPolicy).
    # Sign in once with: sudo tailscale up
    services.tailscale.enable = true;

  };

}
