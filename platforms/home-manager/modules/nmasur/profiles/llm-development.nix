{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.nmasur.profiles.llm-development;
in

{

  options.nmasur.profiles.llm-development.enable = lib.mkEnableOption "LLM coding tools";

  config = lib.mkIf cfg.enable {

    programs.pi-coding-agent = {
      enable = true;

      # Required on Pi's PATH so it can install and run npm/git extensions
      extraPackages = [
        pkgs.nodejs
        pkgs.git
      ];

      # pi-mcp-adapter replaces Pi's built-in MCP; disable it here since the
      # settings file is read-only and the adapter can't do it itself
      settings.extensions = [ "-builtin:mcp" ];

      settings.packages = [
        "npm:billion-context"
        "npm:pi-mcp-adapter"
        "npm:pi-subagents"
        "npm:pi-web-access"
        # "npm:pi-claude-bridge"
        "npm:@juicesharp/rpiv-ask-user-question"
      ];
    };

  };

}
