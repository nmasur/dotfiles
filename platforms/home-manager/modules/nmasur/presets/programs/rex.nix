{
  config,
  pkgs,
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

      # Alt-Shift-J opens jjui in a near-fullscreen floating pane, mirroring the
      # zellij binding. shell = "none" runs jjui directly with no shell, so the
      # server's PATH applies; hence the absolute store path.
      config = pkgs.writeText "init.lua" ''
        rex.action{
          name  = "jjui_float",
          title = "jjui (floating)",
          run   = function(ctx, args)
            -- Start in the focused pane's directory. pwd is reported by the
            -- shell via OSC 7 as a file:// URL (host optional, percent-encoded).
            local cwd
            if ctx.block_id then
              local ok, res = pcall(function()
                return rex.block(ctx.block_id):call("pwd", {})
              end)
              if ok and res and res.pwd then
                local path = res.pwd:gsub("^file://[^/]*", "")
                cwd = path:gsub("%%(%x%x)", function(h)
                  return string.char(tonumber(h, 16))
                end)
              end
            end
            local _, err = rex.session.new_layer{
              bounds = { 0.01, 0.01, 0.98, 0.98 },
              focus  = true,
              layout = rex.layout.block{
                flavor  = "com.superlogical.terminal.shell",
                options = {
                  shell   = "none",
                  cwd     = cwd,
                  command = { "${lib.getExe pkgs.jjui}" },
                  -- jjui shells out to jj (and git, watchman, diff tools), which
                  -- aren't on the server's PATH when no shell runs.
                  path_prepend = {
                    "${config.home.homeDirectory}/.nix-profile/bin",
                    "/etc/profiles/per-user/${config.nmasur.settings.username}/bin",
                    "/usr/bin",
                  },
                  exit    = { on_completion = true },
                },
              },
            }
            if err ~= nil then error(err, 0) end
          end,
        }

        rex.bind("alt+shift+j", "jjui_float")
      '';
    };
  };
}
