# The Arrow
# Home-manager-only config for a temporary Graviton EC2 instance running
# Amazon Linux 2023 with Nix installed (see deploy/aws-arrow).

{ ... }:

{
  nmasur.settings = {
    username = "noah";
    fullName = "Noah Masur";
    host = "arrow";
  };

  nmasur.profiles = {
    common.enable = true;
    linux-headless.enable = true;
    llm-development.enable = true;
    power-user.enable = true;
    work-base.enable = true;
  };

  nmasur.presets.programs.git-work.work = {
    name = "Noah-Masur_1701";
    domain = "take2games.com";
  };

  home.stateVersion = "26.05";
}
