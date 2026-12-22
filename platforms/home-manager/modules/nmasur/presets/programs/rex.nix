{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.nmasur.presets.programs.rex;

  # Same command as the zellij binding: wrapped in noti when it's enabled.
  ghRunWatchCommand = lib.concatMapStringsSep ", " (arg: ''"${arg}"'') (
    (lib.optional config.nmasur.presets.programs.noti.enable (lib.getExe pkgs.noti))
    ++ [
      (lib.getExe pkgs.gh)
      "run"
      "watch"
    ]
  );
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
        -- Start in the focused pane's directory. pwd is reported by the shell
        -- via OSC 7 as a file:// URL (host optional, percent-encoded).
        local function focused_cwd(ctx)
          if not ctx.block_id then return nil end
          local ok, res = pcall(function()
            return rex.block(ctx.block_id):call("pwd", {})
          end)
          if not (ok and res and res.pwd) then return nil end
          local path = res.pwd:gsub("^file://[^/]*", "")
          return (path:gsub("%%(%x%x)", function(h)
            return string.char(tonumber(h, 16))
          end))
        end

        -- ctx.server is set when the session lives on another server. The
        -- Mac's store path doesn't exist there, so run the plain command
        -- through that host's login shell (non-interactive) to get its own
        -- PATH. Locally, shell = "none" skips the shell, so the server's PATH
        -- applies; hence the absolute store path and path_prepend (the tools
        -- shell out to jj, git, gh, etc.).
        local function shell_options(ctx, local_command, remote_command)
          local cwd = focused_cwd(ctx)
          if ctx.server then
            return { cwd = cwd, command = remote_command }
          end
          return {
            shell = "none",
            cwd = cwd,
            command = local_command,
            path_prepend = {
              "${config.home.homeDirectory}/.nix-profile/bin",
              "/etc/profiles/per-user/${config.nmasur.settings.username}/bin",
              "/usr/bin",
            },
          }
        end

        -- Alt-Shift-W watches the current GitHub Actions run in a split pane,
        -- mirroring the zellij binding (wrapped in noti when it's enabled).
        rex.action{
          name  = "gh_run_watch",
          title = "gh run watch (split)",
          run   = function(ctx, args)
            local options = shell_options(
              ctx,
              { ${ghRunWatchCommand} },
              { "gh", "run", "watch" }
            )
            -- Keep the pane open after the run finishes so the result is readable.
            options.exit = { on_completion = false }
            local _, err = rex.session.new_split{
              anchor_id = ctx.block_id,
              direction = "horizontal",
              side      = "after",
              focus     = true,
              layout    = rex.layout.block{
                flavor  = "com.superlogical.terminal.shell",
                options = options,
              },
            }
            if err ~= nil then error(err, 0) end
          end,
        }

        rex.bind("alt+shift+w", "gh_run_watch")

        rex.action{
          name  = "jjui_float",
          title = "jjui (floating)",
          run   = function(ctx, args)
            local options = shell_options(
              ctx,
              { "${lib.getExe pkgs.jjui}" },
              { "jjui" }
            )
            options.exit = { on_completion = true }
            local _, err = rex.session.new_layer{
              bounds = { 0.01, 0.01, 0.98, 0.98 },
              focus  = true,
              layout = rex.layout.block{
                flavor  = "com.superlogical.terminal.shell",
                options = options,
              },
            }
            if err ~= nil then error(err, 0) end
          end,
        }

        rex.bind("alt+shift+j", "jjui_float")

        -- Go to Directory moves from Cmd-Shift-G (default) to Alt-Shift-P,
        -- freeing Cmd-Shift-G for Gitify.
        rex.unbind("cmd+shift+g", "pane.go_to_directory")
        rex.bind("alt+shift+p", "pane.go_to_directory")
      '';
    };
  };
}
