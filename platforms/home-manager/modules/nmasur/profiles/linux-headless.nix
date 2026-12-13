{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.nmasur.profiles.linux-headless;

  # Stronger than the mkDefault used by other profiles, weaker than a plain
  # assignment, so a host can still turn these back on.
  disable = lib.mkOverride 900 false;
in

{

  options.nmasur.profiles.linux-headless.enable =
    lib.mkEnableOption "headless non-NixOS Linux home-manager config (e.g. AL2023/Ubuntu with Nix)";

  config = lib.mkIf cfg.enable {

    # Fix XDG_DATA_DIRS, locales, terminfo, etc. on a distro that isn't NixOS
    targets.genericLinux.enable = true;

    # Let home-manager manage the Nix-provided rebuild tooling
    programs.home-manager.enable = true;

    # Long-running Rex server as a systemd user service. Requires
    # `loginctl enable-linger` for the user (done by the bootstrap script).
    services.rex.enable = lib.mkDefault true;
    nmasur.presets.programs.rex.enable = lib.mkDefault true;

    # NixOS-only rebuild helpers don't apply here
    nmasur.presets.programs.nixpkgs.commands.rebuildNixos = lib.mkDefault (
      pkgs.writeShellScriptBin "rebuild-nixos" ''
        echo "This host is not NixOS; use rebuild-home instead." >&2
        exit 1
      ''
    );

    # Keep the closure small: only the editor core, no LSPs/formatters
    nmasur.presets.programs.helix.minimal = lib.mkDefault true;

    nmasur.presets.programs = {
      atuin.enable = disable; # Full Rust build (overlay busts the cache)
      doas.enable = disable; # Not installed on generic distros
      ghostty.enable = disable; # GUI terminal, pulls in GTK
      notes.enable = disable; # Needs the notes repo and syncing
      yt-dlp.enable = disable;
      weather.enable = disable;
    };

  };
}
