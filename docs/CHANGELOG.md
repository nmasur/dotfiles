# Changelog

## 2026-12-20: relax Delivr minimum username length to 1 character

- **`pkgs/delivr-api/package.nix`**: Patched `src/api/utils/shared-models/accountData.ts` via `postPatch` to lower the `UserDataPolicys.Username` minimum length from 5 to 1 character and update the username regex quantifier from `{3,38}` to `{0,38}` so 1–4 character usernames validate cleanly.
- **`pkgs/delivr-web/package.nix`**: Patched `app/api-client/zod.gen.ts`, `app/pages/(app)/settings/index.vue`, and `app/pages/auth/signup.vue` via `postPatch` to match the 1-character minimum username length and updated regex on the frontend.

## 2026-12-19: fix filebrowser startup race condition on system switch

- **`platforms/nixos/modules/nmasur/services/filebrowser.nix`**: Pass `--config /etc/filebrowser/.filebrowser.json` explicitly in `ExecStart`. Previously, running without `--config` caused Filebrowser to fall back to searching `$HOME`, which triggered `go-homedir` to run `getent passwd <uid>`. Under `DynamicUser = true`, dynamic user resolution failed during switch activations when systemd and NSS/nscd were reloading, exiting with status 2. Also removed `RestartPreventExitStatus = 1` so systemd retries on transient startup failures, and removed the now unnecessary `path = [ pkgs.getent ]` workaround.

## 2026-12-18: work git email derived from full name

- **`presets/programs/git-work.nix`**: Added `work.domain`; `work.email` now defaults to `<fullName lowercased, spaces to dots>@<domain>`. Previously hosts built it from `settings.username`, which gave `noah@` on Linux (username `noah`) instead of `noah.masur@` as on the Mac.
- **arrow, lookingglass**: Now set only `work.domain = "take2games.com"`. The local part is not written in the repo.

## 2026-12-13: arrow Terraform uses S3-native state locking

- **`deploy/aws-arrow/main.tf`**: Replaced the `dynamodb_table` lock with `use_lockfile = true` (Terraform >= 1.10), so the stack can be deployed to accounts that don't have a `terraform-state-lock` table. Bucket and key are still passed at `terraform init` with `-backend-config`.
- First launched in the maestro-dev account (751880654730), with state at `s3://tfstate-751880654730-us-east-1-an/personal/noah/arrow/terraform.tfstate`.

## 2026-12-13: arrow becomes a home-manager-only Graviton host on Amazon Linux 2023

- **`homes/` + `lib/default.nix` + `flake.nix`**: New `homes/<system>/<name>/default.nix` directory for standalone home-manager hosts on non-NixOS Linux. `lib.homeHosts` imports them and `flake.nix` merges them into `homeConfigurations`.
- **arrow**: Moved from `hosts/x86_64-linux/arrow` (full NixOS AMI) to `homes/aarch64-linux/arrow` (home-manager module only). `nixosConfigurations.arrow` and the `arrow-aws` image package are gone; `awsOnlyHosts` is now empty.
- **`profiles/linux-headless.nix`**: New profile for headless non-NixOS Linux: `targets.genericLinux`, Rex server as a systemd user service (`services.rex`) plus the Rex client preset, minimal Helix, and disables atuin (full Rust build because the overlay busts the binary cache), doas, ghostty, notes, yt-dlp, and weather. `rebuild-nixos` prints an error instead.
- **`presets/programs/helix.nix`**: Added `nmasur.presets.programs.helix.minimal`, which drops all language servers and formatters (removes the packer, terraform-ls, and bash-language-server builds). The `xterm` wrapper is only built when `i3.terminal` is defined, so Helix no longer requires a GUI terminal.
- **`deploy/aws-arrow/`**: New Terraform for a `t4g.medium` running the latest AL2023 arm64 AMI, with no inbound security-group rules (SSM only), IMDSv2, an encrypted 40 GiB gp3 root volume, and user-data `bootstrap.sh`. On first boot the script installs Nix with the Determinate installer, creates the user with passwordless sudo, writes `authorized_keys` from the `ssh_public_keys` variable (default: the `personal` key also trusted by the NixOS openssh preset), enables lingering, runs `home-manager switch` (pinned via `--inputs-from` the dotfiles flake), and sets fish as the login shell.
- Result: arrow's closure dropped from 2.6 GiB to 1.8 GiB of downloads. The only real compiles left are terraform (unfree, so not cached), `gh-collaborators`, and `osc`. Not yet tested on a live instance. Tailscale for Rex is deferred to a later phase.

## 2026-12-13: enable OIDC_REMEMBER_ME for Mealie

- **`platforms/nixos/modules/nmasur/presets/services/mealie/mealie.nix`**: Added `OIDC_REMEMBER_ME = "true";` to `services.mealie.settings` so OIDC logins issue a persistent `mealie.access_token` cookie with `Max-Age` matching `TOKEN_TIME` (7200 hours / 300 days) instead of a session-only cookie. Also updated the Mealie snippet in `docs/oidc-services.md`.

## 2026-12-13: bind alt-shift-j to a floating jjui pane in Rex

- **`platforms/home-manager/modules/nmasur/presets/programs/rex.nix`**: Set `programs.rex.config` to write `~/.config/rex/init.lua` with a `jjui_float` action bound to `alt+shift+j`. It opens `jjui` directly (`shell = "none"`, absolute store path) in a floating layer covering 98% of the window, mirroring the zellij binding. Untested: the pane's starting directory may need to be set from the focused block's cwd.

## 2026-12-12: include default ETM MACs and hmac-sha2-256 in OpenSSH preset

- **`platforms/nixos/modules/nmasur/presets/services/openssh.nix` / `platforms/nixos/modules/nmasur/presets/services/cloudflared.nix`**: Moved `services.openssh.settings.Macs` from `cloudflared.nix` into `openssh.nix` and expanded it to include NixOS's recommended ETM MACs (`hmac-sha2-512-etm@openssh.com`, `hmac-sha2-256-etm@openssh.com`, `umac-128-etm@openssh.com`) along with `hmac-sha2-512` (for Cloudflare Tunnel browser SSH) and `hmac-sha2-256` (for iOS SwiftNIO SSH clients such as the Rex app). Previously, setting `Macs = [ "hmac-sha2-512" ]` in `cloudflared.nix` overrode the option default rather than merging with it, leaving `hmac-sha2-512` as the only accepted MAC.

## 2026-12-12: add rex server NixOS module and preset

- **`flake.nix` / `flake.lock`**: Added `rex` flake input (`https://pkgs.superlogical.com/rex/nix/stable.tar.gz`) following `nixpkgs`.
- **`lib/default.nix`**: Imported `inputs.rex.nixosModules.default` in `buildNixos` and `generateImage`, and `inputs.rex.homeManagerModules.default` in `buildHome` and `homeModule`.
- **`platforms/nixos/modules/nmasur/presets/services/rex.nix`**: Created `nmasur.presets.services.rex` preset enabling the shared server (`services.rex.enable = true`), adding the primary user to the `rex` group, and configuring a login shell (`fish`/`bash`) on `users.users.rex` so terminals started by the system `rex` account do not exit immediately under NixOS's default `nologin` shell for system users.
- **`platforms/nixos/modules/nmasur/profiles/base.nix`**: Enabled `nmasur.presets.services.rex.enable` by default across NixOS hosts.

## 2026-11-18: fix starship jj timeout warnings (slow watchman client startup)

- **Root cause**: starship's jj modules run `jj` several times per prompt, each snapshotting the working copy. With `fsmonitor.backend = "watchman"`, jj's watchman client resolves the socket by running `watchman get-sockname` on every command, and the watchman CLI takes ~110ms just to start (even `watchman --help`). The server itself answers in ~0.4ms. In `platform-api` this made `jj log -r @` take ~140ms (vs ~30ms with no fsmonitor), and parallel jj modules contending for the working-copy lock pushed prompts past starship's 500ms default, logging `Executing command "jj" timed out`.
- **`jujutsu.nix`**: On Darwin, set `WATCHMAN_SOCK` to the server socket so jj skips the CLI lookup (140ms -> 30ms, watchman stays enabled). Caveat: jj can no longer auto-start the watchman server; if it isn't running, jj silently falls back to a full scan.
- **`starship.nix`**: Raised `command_timeout` to 2000ms as a safety net for large snapshots.

## 2026-11-16: fix occasional terminal crash on zellij switch-session

- **Root cause**: the zellij 0.45.1 client leaks one socketpair (2 fds) per `switch-session`. Reproduced with two throwaway sessions: 10 → 33 fds over 12 switches. A client lives as long as its Ghostty window, and macOS gives GUI-launched processes a soft `RLIMIT_NOFILE` of 256 (`launchctl limit maxfiles`). After ~120 switches the client hits EMFILE. Its `assert_socket` liveness probe of the target then fails, so it treats the session as dead and spawns a new server under the same name. That server takes over the socket path, which orphans the real server (still running but unreachable). The new server then panics at `zellij-utils/src/ipc.rs:409` with "Too many open files" and the terminal exits. The log showed this signature three times (2026-11-08, 11-09, 11-16), and each one left a pair of servers sharing a socket name.
- **`zellij.nix`**: Ghostty's `initial-command` now goes through a `zellij-high-nofile` wrapper that raises the soft fd limit to 65536 before `exec zellij`, so the leak would need ~32k switches in one window to matter.
- **`zellij.nix`**: `zellij-switch-to-last` used `return 1` outside a function, which bash rejects and then carries on. It now uses `exit 1`, so an empty last-session file no longer overwrites the state file and runs `switch-session` with no name.

## 2026-11-15: update api flake input to bump @actual-app/api to 26.10.0 and fix caddy build

- **`flake.lock`**: Updated `api` input (`github:nmasur/api`) from `55e0de89` to `4e310cf4` so `api-actual` uses `@actual-app/api` 26.10.0 matching `actual-server` 26.10.0 (`1787013118115_add_account_groups.sql`) and resolves `out-of-sync-migrations` errors on `budget1`.
- **`pkgs/caddy/package.nix`**: Overrode `postConfigure` on `pkgs.caddy.withPlugins` to use `rm -f` across `cmd/x509rootsfallback.go`, `caddy/cmd/x509rootsfallback.go`, and `vendor/github.com/caddyserver/caddy/v2/cmd/x509rootsfallback.go` so `nix-caddy-withplugins` builds cleanly with nixpkgs' Caddy 2.11.7 derivation.

## 2026-10-25: fix pgweb/mathesar postgresql.target dependency and refresh all DB collations

- **pgweb & mathesar**: Added `requires = [ "postgresql.target" ];` to `systemd.services.pgweb` (`platforms/nixos/modules/nmasur/presets/services/pgweb.nix`) and `"postgresql.target"` to `systemd.services.mathesar.requires` (`platforms/nixos/modules/nmasur/presets/services/mathesar/mathesar.nix`). Previously they only set `after = [ "postgresql.target" ]`, allowing `switch-to-configuration` to start `pgweb.service` before `postgresql.target` was queued and causing `pgweb` to fail with `connect: no such file or directory` on `/run/postgresql/.s.PGSQL.5432`.
- **PostgreSQL collation version refresh**: Updated `systemd.services.postgresql-setup.preStart` (`platforms/nixos/modules/nmasur/presets/services/postgresql.nix`) to iterate over all databases with `datallowconn` in `pg_database` and run `ALTER DATABASE ... REFRESH COLLATION VERSION;` instead of only refreshing `template1` and `postgres`.

## 2026-10-24: fix build failures for NixOS swan

- **Nextcloud**: Upstream NixOS removed `services.nextcloud.config.adminpassFile` and `services.nextcloud.config.adminuser`. Removed `adminpassFile` from `services.nextcloud.config`, updated `services.prometheus.exporters.nextcloud` to reference `config.secrets.nextcloud.dest` directly as `passwordFile` and set `username = "root"`, and added ordering dependencies on `nextcloud-secret` for `prometheus-nextcloud-exporter.service`.
- **Bazarr**: Replaced obsolete `services.bazarr.listenPort` with `services.bazarr.settings.general.port` in Caddy reverse proxy upstream (`arr.nix`) and Grafana dashboard matcher (`grafana.nix`).
- **pyopenjtalk-plus**: Added `overlays/pyopenjtalk-plus.nix` disabling `test_run_njd_from_mecab_invalid_input_should_not_break_next_call`, which fails under Python 3.14 due to an exact string match assertion on the `TypeError` message ("Expected str, got int" vs expected "must be str").
- **calibre**: Added `overlays/calibre.nix` setting `doInstallCheck = false`, bypassing upstream failure in `test_speech_dispatcher` caused by `speechd-minimal` omitting Python bindings in nixpkgs.


## 2026-10-17: removed post-TUI lag tooling

- With the root cause fixed (starship notifications, below), removed the `lag-triage` module: `lag-triage`, `unlag`, `lag-sample`, `term-probe`, the PTY repro script, the flight recorder filter and the Ctrl-b `heal-autosuggest` binding. Also deleted its `power-user.nix` enable and `~/.local/state/lag-triage`.
- The zellij `fish-no-query-term` wrapper now only exports `fish_features=no-query-term` before starting fish; the recorder is gone.

## 2026-10-17: post-TUI lag ROOT CAUSE — starship cmd_duration notifications

- The first timestamped episode (fish 4.9.3, fresh zellij session) showed fish handling keys in ~1ms, but every prompt took **~2s**, blocked on one child process. After Ctrl-b, prompts dropped to ~50ms.
- Cause: `starship.nix` set `cmd_duration.show_notifications = true` on darwin only (`min_time_to_notify = 30000`). On macOS, sending that notification blocks `starship prompt` for ~2s (measured: 0.03s with `--cmd-duration=100` vs 2.02s with `--cmd-duration=600000`). fish keeps `$CMD_DURATION` until another command actually executes. So after any command over 30s (i.e. every TUI session), every prompt redraw re-sent the notification and froze the shell for 2s: Enter on an empty line, vi mode switches, repaints.
- This explains every observation: macOS-only (Linux had notifications off), "post-TUI" (TUIs are the long commands), and why the toggle "cured" it. Executing *any* command resets `$CMD_DURATION`; autosuggestions were never involved. The 2026-08/09 entries blaming fish autosuggestions, query-term and thread pools were wrong.
- Fix: `show_notifications = false` everywhere. Verified: the real config with a 10-minute duration renders in 0.05s and still shows the duration.

## 2026-10-17: disable atuin tests

- Added `overlays/atuin.nix` to disable atuin 18.23.0's `checkPhase`. Its
  PTY-driven e2e tests (`tests/e2e_capture.rs`, `tests/e2e_pty.rs`, notably the
  bash-preexec variants) time out in the darwin build sandbox ("timed out
  waiting for shell session ID", `captured: []`), which broke
  `nh home switch` for `lookingglass` after the flake update. atuin isn't in
  the binary cache for aarch64-darwin, so it gets built locally. Skipping
  individual tests wasn't viable: cargo stops at the first failing test binary,
  hiding later failures behind ~13-minute rebuilds. The 554 unit tests passed.

## 2026-10-17: fix flake check for AWS-only arrow

- `nix flake check` (run by the weekly Update Flake workflow) failed evaluating `packages.x86_64-linux.arrow-iso`: arrow now imports `amazon-image.nix` directly, which conflicts with the `iso` and `qcow-efi` generator formats (`boot.loader.timeout` 1 vs 10, and similar).
- `flake.nix` now has an `awsOnlyHosts = [ "arrow" ]` list; those hosts only get the `-aws` image. `arrow-iso` and `arrow-qcow` are no longer exported.

## 2026-10-15: post-TUI lag — re-investigation, timestamped recorder

- **Status: root cause still unproven.** Not reproducible in fresh shells: a PTY harness (with and without a real zellij 0.45.1 session, fish 4.9.3, the real config and a copy of the real history) showed no echo-latency change after hx (with nixd/marksman/rumdl running), jjui, yazi, vim, less, lazygit or Claude Code, nor with huge history autosuggestions or concurrent history writers.
- New facts:
  - Timeline: fish 4.8.0 first landed in the store on 2026-07-05 and the first lag fix attempt was 2026-08-08. 4.8.0 changed history timestamps/merging (fish #10300), which is the data autosuggestions search on every keystroke.
  - Today's (2026-10-15) lag was in a 36-day-old fish **4.8.1** pane. 57 of 85 running fish processes are still 4.8.1 (started before 4.9.3 was installed on 2026-09-24); there is no evidence yet either way that 4.9.3 shells lag. Long-lived shells are the main difference from every failed reproduction.
  - In the shell history, the command run right before a heal was `hx` in 4 of the 5 cases with usable context (Helix, not previously on the trigger list).
- Corrections to earlier entries: the thread-pool starvation theory (2026-08-31) is not supported. In all September flight logs every enqueued work item was picked up by a worker (2090/2090). The September logs had no timestamps, so they cannot show whether fish was slow to handle keys or the delay was downstream (zellij/ghostty). In most pre-heal windows fish handled keys one at a time with a repaint after each (no input backlog), which weakly points away from fish's input loop.
- Recorder upgrade (`zellij.nix` `fish-no-query-term`, `lag-triage/flight_filter.pl`): when `~/.local/state/lag-triage/RECORD` exists, new pane shells stream `FISH_DEBUG` through a FIFO into a Perl filter that adds millisecond timestamps and redacts typed/pasted content and command lines (the September logs contained pasted secrets in clear text). Added `reader-render`, `complete`, `autoload`, `history` and `uvar-notifier` categories. `config.fish` now drops `FISH_DEBUG`/`FISH_DEBUG_OUTPUT` so subshells and `fish -c` children no longer write into the recorder's path (they previously truncated the same log file).
- `heal-autosuggest` (Ctrl-b) now first copies the last 20k lines of the pane's timestamped log to `~/.local/state/lag-triage/episodes/`, so pressing it during a lag preserves the evidence. Next step: analyze the first episode (time from each `Read byte` to the following `Writing terminal command` decides fish-side versus downstream).

## 2026-10-11

- **Configured `arrow` host for AWS EC2 deployment**:
  - Imported `${modulesPath}/virtualisation/amazon-image.nix` in `hosts/x86_64-linux/arrow/default.nix` for native EC2 configuration (EBS root filesystem with auto-resize, partition auto-growth, serial console on `ttyS0`, and EC2 udev utilities).
  - Explicitly disabled `boot.loader.systemd-boot` and enabled BIOS `boot.loader.grub` to override `systemd-boot` default set by the server profile on non-UEFI EC2 partition layouts.
  - Enabled `nmasur.presets.services.openssh-aws.enable` to resolve SSH `PermitRootLogin` conflicting definitions between the base SSH preset and `amazon-image.nix`.
  - Added `ssm-user` to the `wheel` group for elevation when connecting via AWS Systems Manager Session Manager.
  - Removed obsolete dummy `fileSystems."/boot"` and `fileSystems."/"` declarations.

## 2026-09-29

- **Added Valheim dedicated server package, service, and preset**:
  - Added `steam-fetcher` (`github:nix-community/steam-fetcher`) flake input with `inputs.nixpkgs.follows = "nixpkgs"`.
  - Added `inputs.steam-fetcher.overlay` to system overlays in `lib/default.nix`.
  - Added `pkgs/valheim-server/package.nix` wrapping the Valheim dedicated server with modern `buildFHSEnv`, updated to latest release 1.0.16 (Steam depot `896661`, manifest `1285123405092214913`), with graceful fallback for non-x86_64-linux platforms.
  - Added `overlays/valheim.nix` exposing `valheim-server`, `valheim-server-unwrapped`, and `fetchValheimThunderstoreMod` for compatibility.
  - Added NixOS service module `platforms/nixos/modules/services/valheim.nix` defining `services.valheim`:
    - Manages dedicated user/group `valheim` and systemd service `valheim.service`.
    - Supports runtime decryption/loading of server password via `passwordFile` (avoiding plaintext secrets in the Nix store) as well as fallback `password` string option.
    - Configures firewall rules for Valheim UDP ports (`port`, `port + 1`, `port + 2`).
    - Configures admin, permitted, and banned Steam ID list files.
  - Added preset module `platforms/nixos/modules/nmasur/presets/services/valheim/valheim.nix` with options for `nmasur.presets.services.valheim.enable`:
    - Wires up `secrets.valheim-password` with encrypted secret file `valheim-password.age` and sets `systemd.services.valheim-password-secret` dependency before `valheim.service`.
    - Adds `valheim = "valheim.masu.rs"` hostname to `flake.nix` and configures `nmasur.presets.services.cloudflare.noProxyDomains = [ hostnames.valheim ]` for DNS-only UDP routing.
    - Adds `valheim.enable = lib.mkDefault false;` under `services` in `platforms/nixos/modules/nmasur/profiles/communications.nix`.

- **Separated Restic backup repositories per host**:
  - Updated `services.restic.backups.default.repository` in `platforms/nixos/modules/nmasur/presets/services/restic/restic.nix` to append `/${config.networking.hostName}`, isolating backups by host in S3 (e.g., `.../restic/flame` and `.../restic/swan`).
  - Enabled `services.restic.backups.default.initialize = true` to automatically initialize the repository in S3 if it does not already exist.
  - Resolves exclusive lock contention during post-backup `forget --prune` when multiple servers run scheduled backups in overlapping windows.

## 2026-09-19

- **Fixed missing user attribute and deprecations during flake check**:
  - Fixed evaluation failure in `platforms/nixos/modules/nmasur/presets/services/lightdm.nix` when resolving `config.home-manager.users.${username}.programs.fish.enable` by providing an `or true` fallback, accounting for home-manager removal from NixOS modules.
  - Removed deprecated `programs.rofi.pass = { };` definition in `platforms/home-manager/modules/nmasur/presets/programs/rofi/default.nix` which caused assertion errors following the removal of `rofi-pass` in upstream home-manager and nixpkgs.
  - Added safety fallbacks using `config.users.users.${username}.home` in `notes-git-sync` and `hammerspoon` modules when referencing user directories via `config.home-manager.users.${username}`.

## 2026-09-12

- **Integrated `api` service for `flame`**:
  - Added `github:nmasur/api` as a flake input with `inputs.nixpkgs.follows = "nixpkgs"`.
  - Added hostname `api = "api.masu.rs"`.
  - Added `inputs.api.overlays.default` to system overlays and `inputs.api.nixosModules.default` to `buildNixos` and `generateImage` modules in `lib/default.nix`.
  - Created preset `platforms/nixos/modules/nmasur/presets/services/api/api.nix` with options for `nmasur.presets.services.api.enable`:
    - Configures `services.api.enable = true` and `services.api.hostname = hostnames.api`.
    - Configures `services.api.backends.actual` with `actualServerUrl`, `apiKeysFile`, `serverPasswordFile`, and budget sync ID files for `budget1` and `budget2`.
    - Added secret definitions for `api-actual-keys`, `api-actual-budget1-sync-id`, and `api-actual-budget2-sync-id` owned by `api_actual` with prefixes `API_KEYS=`, `ACTUAL_SYNC_ID_BUDGET1=`, and `ACTUAL_SYNC_ID_BUDGET2=`.
    - Reused `config.secrets.actualbudget-password.dest` for upstream Actual server password.
    - Ordered `systemd.services.api-actual` after and required by `postgresql-setup.service`, secret services, and `actual.service`.
    - Added PostgreSQL peer authentication for `api_actual` (`local api_actual api_actual peer`) and database backup via `services.postgresqlBackup.databases = [ "api_actual" ]`.
    - Added `systemd.services.postgresql-setup.preStart` hook in `postgresql.nix` to refresh collation version on `template1` and `postgres` (`ALTER DATABASE ... REFRESH COLLATION VERSION`), preventing database creation failure after glibc upgrades.
    - Mounted generated `caddyRoutes` onto `nmasur.presets.services.caddy.routes`.
    - Added `hostnames.api` to `services.cloudflare-dyndns.domains`.
    - Added `/var/lib/api-actual` to restic backups.
  - Enabled `nmasur.presets.services.api` and disabled `actualtap` in `platforms/nixos/modules/nmasur/profiles/communications.nix`.

## 2026-09-07

- **Configured OpenID Connect (OIDC) authentication for Paperless-ngx**:
  - Added secret management for `paperless-oidc-secret.age` via `secrets.paperless-oidc-secret` owned by `paperless:paperless` (0440).
  - Configured `systemd.services.paperless-oidc-secret-secret` to run before and be required by all Paperless units, dynamically generating `/var/private/paperless-env` with `PAPERLESS_SOCIALACCOUNT_PROVIDERS` configured for Pocket ID (`auth.masu.rs`) using `client_id = "e6ff7fce-8e67-4c66-8f32-5ec3db4740a9"`, `oauth_pkce_enabled = true`, and email authentication linking (`email_authentication = true`, `verified_email = true`) in the native `APPS` schema.
  - Added `services.paperless.environmentFile = "${config.secretsDirectory}/paperless-env"` to securely pass the OIDC configuration to Paperless services without exposing secrets in the Nix store.
  - Configured Paperless settings to enable `allauth.socialaccount.providers.openid_connect` in `PAPERLESS_APPS` and enabled `PAPERLESS_REDIRECT_LOGIN_TO_SSO`.
  - Configured reverse proxy trust settings (`PAPERLESS_USE_X_FORWARD_HOST`, `PAPERLESS_PROXY_SSL_HEADER`, and `PAPERLESS_TRUSTED_PROXIES`) to ensure callback URIs preserve the `https://` scheme behind Caddy.
  - Fixed `systemd.services.paperless-secret` to order before and be required by `paperless-scheduler.service` instead of non-existent `paperless.service`.

- **Configured real client IP forwarding for Jellyfin reverse proxy**:
  - Added a `map` handler to Jellyfin's Caddy route in `platforms/nixos/modules/nmasur/presets/services/jellyfin.nix` to resolve `{client_ip}` using Cloudflare's `CF-Connecting-IP` header when available, falling back to `{http.request.remote.host}` for direct local LAN connections.
  - Configured `reverse_proxy.headers.request.set` to forward `X-Real-IP`, `X-Forwarded-For`, and `X-Forwarded-Proto` with the resolved client IP and request scheme to Jellyfin.

- **Configured OpenID Connect (OIDC) authentication for Nextcloud**:
  - Added `user_oidc` to `services.nextcloud.extraApps`.
  - Added secret management for `nextcloud-oidc-secret.age` via `secrets.nextcloud-oidc-secret` with owner `nextcloud` and group `nextcloud` (0440).
  - Configured `systemd.services.nextcloud-oidc-secret-secret` to be required by and order before `nextcloud-setup.service`.
  - Set `services.nextcloud.settings.overwriteprotocol = "https"` to ensure correct scheme handling for redirect URIs behind reverse proxy.
  - Configured automated idempotent upsert of the Pocket ID provider via `systemd.services.nextcloud-setup.postStart` running `nextcloud-occ user_oidc:provider pocket-id` with client ID `c8a32c58-a781-4f14-9070-f498fdfda438`, `--clientsecret-file`, discovery URI `https://${hostnames.auth}/.well-known/openid-configuration`, `--mapping-uid="preferred_username"`, and `--unique-uid=0` to connect OIDC logins directly to existing local Nextcloud accounts.
  - Updated `docs/oidc-services.md` with the verified configuration and callback URI (`https://cloud.masu.rs/apps/user_oidc/code`).

## 2026-09-06

- **Configured OpenID Connect (OIDC) authentication for Immich**:
  - Configured `services.immich.settings.oauth` with OIDC settings pointing to Pocket ID (`auth.masu.rs`), using client ID `1f4e0f8d-6cee-4d67-8d53-74bf6c18ae09`.
  - Added secret management for `immich-oidc-secret.age` via `secrets.immich-oidc-secret` with owner `immich` and group `shared` (0440).
  - Wired client secret substitution using NixOS's native `clientSecret._secret = config.secrets.immich-oidc-secret.dest`, leveraging `utils.genJqSecretsReplacement` with systemd `LoadCredential`.
  - Configured `systemd.services.immich-server` to order after `immich-oidc-secret-secret.service`.
  - Updated `docs/oidc-services.md` with the verified configuration and redirect URIs.

- **Fixed OpenSSH authorized principals certificate authentication for Cloudflare Tunnel**:
  - Replaced manual `environment.etc."ssh/authorized_principals/${username}"` symlink and `Match User` config with NixOS native `users.users.<name>.openssh.authorizedPrincipals`.
  - Root cause: `environment.etc` without an explicit `mode` creates symlinks pointing into `/nix/store`, which has group-writable mode `0775` (`nixbld` group). Under `StrictModes yes`, sshd refused authentication with `bad ownership or modes for directory /nix/store`, causing certificate principal matching to fail with `Certificate does not contain an authorized principal`.
  - Setting `users.users.<name>.openssh.authorizedPrincipals` causes NixOS to generate `/etc/ssh/authorized_principals.d/<name>` with `mode = "0444"`, copying the file instead of symlinking into the store, and automatically configuring `services.openssh.settings.AuthorizedPrincipalsFile = "/etc/ssh/authorized_principals.d/%u"`.
  - Also added `mode = "0444"` to `/etc/ssh/ca.pub` and moved `TrustedUserCAKeys` into `services.openssh.settings`.

- **Configured OpenID Connect (OIDC) authentication for Mealie**:
  - Configured `services.mealie.settings` with OIDC settings pointing to Pocket ID (`auth.masu.rs`), using client ID `040925ed-b39e-4442-b8e8-369c948c0cd2`.
  - Added secret management for `mealie-oidc-secret.age` via `secrets.mealie-oidc-secret`, using `prefix = "OIDC_CLIENT_SECRET="` to generate an environment file.
  - Configured `services.mealie.credentialsFile` to load the client secret via systemd's `EnvironmentFile` without exposing it in the world-readable Nix store or systemd unit file.
  - Configured `systemd.services.mealie` to order after `mealie-oidc-secret-secret.service`.
  - Updated `docs/oidc-services.md` with the verified configuration and callback URI (`https://cooking.masu.rs/login`).

- **Configured OpenID Connect (OIDC) authentication for Actual Budget**:
  - Configured `services.actual.settings` with `loginMethod = "openid"` and `openId` settings pointing to Pocket ID (`auth.masu.rs`), using client ID `92afe9f8-7ef6-42ab-8a06-701df3c7179d`.
  - Added secret management for `actualbudget-oidc-secret.age` via `secrets.actualbudget-oidc-secret`, set with owner `actualbudget` and group `shared` (0440).
  - Configured `systemd.services.actual` to order after the decrypted secret service and granted the dynamic unit access via `SupplementaryGroups = [ "shared" ]` and `PrivateUsers = false`.
  - Updated `docs/oidc-services.md` with the verified callback URI (`https://money.masu.rs/openid/callback`) and NixOS configuration snippet.

## 2026-09-03: Ctrl-b did nothing because home-manager was never switched; two-phase toggle

- "Ctrl-b does nothing" root cause: the binding was built into the flake but never activated. The deployed `~/.config/fish/functions/` had no `heal-autosuggest.fish` and no `\cb` binding (0 matches), while the freshly-built config had both. On this setup a system rebuild does not switch home-manager — activation needs the home rebuild (`rebuild-home` / the Alt-Shift-H binding, i.e. `home-manager switch --flake`) followed by a fresh pane so `config.fish` re-runs `fish_user_key_bindings`. No fix works until it is actually activated; this should be the FIRST check next time a "did nothing" is reported.
- Made `heal-autosuggest` a two-phase toggle (chosen by the user over `exec fish`, to preserve the session): disable autosuggestions, `commandline -f repaint`, re-enable, `commandline -f repaint`. Grounded in `reader.rs` `update_autosuggestion`, which clears the wedged `in_flight_autosuggest_request` only on a repaint taken while autosuggestions are disabled. The old one-liner and the `fish_postexec` hook did a single back-to-back `set 0; set 1` with no disabled-state repaint, which likely never flushed the stuck request — matching the manual cure, which had prompt cycles between the off and the on. Still unverified against the real bug (not reproducible in a harness); confirm by activating, then pressing Ctrl-b in a live lagging shell.
- If the two-phase toggle still does not cure once activated: fall back to `exec fish` on the key (guaranteed per the user's day-one report that a fresh shell always fixes it), and capture a flight-recorder log for the upstream fish report.

## 2026-09-01: postexec hook fires but does not cure — moved heal to a keybinding

- Honest status: the `fish_postexec` self-heal hook IS registered and DOES fire (verified in the real config), yet the lag persists. So toggling `fish_autosuggestion_enabled` off/on from `fish_postexec` does not cure it, even though the user typing the same `set … 0; set … 1` at the prompt does.
- Why (code-level): variable dispatch is synchronous (`env_dispatch.rs` → `reader_set_autosuggestion_enabled` on every `set`), so the two sets net to no change and schedule a repaint. That repaint only has effect from inside the reader's active input loop. `fish_postexec` runs BETWEEN commands, outside that loop, so its effect is superseded before the next prompt. A key binding runs inside the loop; `fish_postexec` cannot.
- Change: bound **Ctrl-b** to a new `heal-autosuggest` function (toggle + `commandline -f repaint`) via `fish_user_key_bindings` (Ctrl-g was already taken). Verified that when `fish_user_key_bindings` runs to completion — as it does in the real config, since the existing `\cn` etc. work (`__fish_config_interactive.fish:105`) — `\cb` binds to heal-autosuggest and the toggle resets the variable. NOT verified to cure the real lag: the bug still cannot be reproduced in a harness, so only a test in a live lagging shell can confirm. The `fish_postexec`/`fish_cancel` hook is kept (harmless) but is no longer considered the fix.
- Guaranteed fallback if Ctrl-b does not cure: a fresh shell (`exec fish`), which the user has confirmed from the very start always fixes it — Ctrl-b can be rebound to that. The only path to a truly automatic fix is a flight-recorder capture (`~/.local/state/lag-triage/RECORD`) of the reader during an actual episode, then an upstream fish report.

## 2026-08-31 (evening): self-heal hook was never firing — fish cannot autoload event handlers

- The `__autosuggestion_unwedge` hook did not work because it was installed via `programs.fish.functions`, which writes to fish's **autoload** directory — and fish only registers `--on-event` handlers when a function is actually loaded, which never happens for a hook nothing calls by name. Verified in a PTY test: the autoloaded handler never fires; the identical definition `source`d eagerly fires immediately. (The zellij module's `__fish_update_cwd_osc` works as an autoloaded event function only because it overrides a function fish itself loads.)
- Meanwhile the user confirmed the instant back-to-back toggle (`set -g fish_autosuggestion_enabled 0 && set -g fish_autosuggestion_enabled 1`) cures a lagging shell — so the handler body is right; only its registration was broken.
- Fix: the handler is now defined eagerly in `config.fish` via `programs.fish.interactiveShellInit` (lag-triage module), registered on **fish_postexec** (fires after every command — the moment TUIs exit) and **fish_cancel** (fires on Ctrl-C at the prompt), so a bare Ctrl-C is an instant no-command cure. Verified in an interactive PTY against the actual nix-generated snippet: registers at startup, fires on both events, still respects a deliberate manual disable.
- Coverage note: if a wedge forms with no command running (and no Ctrl-C), it heals at the next command; worst-case lag window is "until you run anything or press Ctrl-C".

## 2026-08-31 (later): automatic self-heal hook

- Confirmed by A/B in the live shell: after curing the lag with `set -g fish_autosuggestion_enabled 0`, re-enabling with `1` does **not** bring the lag back — the toggle resets the wedged autosuggestion state rather than merely masking it.
- Added `__autosuggestion_unwedge` (lag-triage module): a `fish_postexec` event handler that toggles `fish_autosuggestion_enabled` off/on after every command — i.e. at the exact moment a TUI has just exited, when the wedge forms. Builtins only, no visible output (verified in an interactive PTY test), and it skips the reset when the user has deliberately disabled autosuggestions.
- Honest caveat: the manual cure had keystrokes between the off and the on; whether the instant off/on inside an event handler resets the same reader-internal state is unproven. The flight recorder therefore STAYS ARMED (`~/.local/state/lag-triage/RECORD`) until the hook has survived normal use for a while. If lag recurs despite the hook: cure manually (`set … 0`, type a few chars, `set … 1`), and keep the flight log for that pid — then the hook needs the stronger form (disable at postexec, re-enable one prompt-cycle later, scoped to TUI commands).
- Limitations by design: the hook fires only in shells that run commands, so a wedge formed without any command executing in that shell (if that is possible — e.g. floating-pane TUIs never touch the pane shell) would not be healed until the next command runs there.

## 2026-08-31: culprit confirmed — fish's autosuggestion pipeline

- A/B test in a live lagging shell (pid 56089): `set -g fish_autosuggestion_enabled 0` (builtin only, nothing else) **instantly cured the lag**. The post-TUI typing lag is in fish 4.8.1's autosuggestion pipeline.
- Sampling that shell afterwards showed it had **only one thread** (the main thread): the poisoned state is main-thread-side bookkeeping, not a hung worker still sitting in the process. Source review (`src/threads/threads.rs`, `src/threads/debounce.rs`): `ThreadPool::perform` silently queues work with no spawn and no wake when it believes `total_threads == max_threads` — a leaked `total_threads` count (workers that died without decrementing, e.g. across a TUI's lifetime) would strand all future autosuggestion work forever; the Debounce then abandons its token every 500ms and re-enqueues per keystroke. The exact step that delays keystroke *echo* is still unproven — the flight recorder (armed via `~/.local/state/lag-triage/RECORD`) logs the reader's per-keystroke behavior and will capture it on the next occurrence in a recorded shell.
- Precedent: fish had a closely-related bug class before (#11841 — unread terminal query responses "causing noticeable lags"). No fish release newer than 4.8.1 exists, so no upstream fix to adopt; an upstream report with the flight-recorder capture is the path to a real fix.
- Practical interim cure (harmless, instant, in the lagging shell): `set -g fish_autosuggestion_enabled 0`, and re-enable with `1` — whether lag returns on re-enable is the next discriminating datum.

## 2026-08-30 (later): sampler attach CURES the lag — wedged-thread evidence + flight recorder

- Major new datum: in a lagging shell, running `mkdir` + `/usr/bin/sample $fish_pid … &` + `disown` **cured the lag instantly**, before any planned reset/toggle test could run. Plain external commands do NOT cure it (the 2026-08-29 triage ran many and the lag survived), so the distinguishing action is the sampler **attaching and suspending/resuming fish's threads**. Conclusion: a fish-internal thread/wait is wedged (missed wakeup or stuck blocking wait), and per-keystroke work at the main commandline stalls against it; suspension/resume kicks it loose. Consistent with: `read` prompts unaffected (no autosuggestion/highlight pipeline), subshells immune (fresh threads), raw input clean. The captured sample (`~/.local/state/lag-triage/fish-sample.txt`) shows only the post-cure state — sampling is a cure, not a capture.
- Therefore the observer must be running BEFORE the lag starts: the `fish-no-query-term` wrapper is now a **flight recorder** — `touch ~/.local/state/lag-triage/RECORD`, then every newly spawned pane shell logs `FISH_DEBUG=reader,term-support,proc-termowner,iothread,fd-monitor,topic-monitor` to `~/.local/state/lag-triage/flight/fish-<ts>-<pid>.log` (3-day auto-cleanup; remove RECORD to disable, zero overhead when off). When lag next occurs, the log already contains what each keystroke did during the lag.
- `lag-sample` now takes a PID and should be run from a DIFFERENT pane (`echo $fish_pid` — a builtin — in the lagging shell to get it), since attaching from inside cures the lag.
- **Next-occurrence checklist (in order, least perturbing first):** (1) in the lagging shell, builtins only: `set -g fish_autosuggestion_enabled 0` → type at the real commandline; if cured, the autosuggestion/debounce path is implicated (a worker thread was seen in `HistorySearch::go_to_next_match`); (2) still laggy: `fish_default_key_bindings` → test (vi-mode path); (3) from another pane: `kill -WINCH <pid>` → test, then `kill -CONT <pid>` → test (discriminates reader-wakeup vs generic unwedge; if WINCH cures, a window resize would too); (4) from another pane: `lag-sample <pid>` while typing in the lagging pane; (5) immediately save the flight log for that pid.

## 2026-08-30

- **The post-TUI typing lag is NOT resolved** by the `fish-no-query-term` wrapper: lag recurred in a fresh zellij session after exiting Claude Code, in a shell verified (via `ps eww`) to have `fish_features=no-query-term` in its environment. The query-term reader-degradation bug proven on 2026-08-29 is real (and the wrapper stays as hardening against it), but it is not the mechanism behind this lag. Downgraded the entry below from "root cause" to "a root cause".
- Known constraints on the real mechanism: per-keystroke lag at the main fish commandline; fish `read` prompts unaffected; raw input reaches the pane practical as plain bytes; a subshell/`exec fish` cures it (process-local state). Note the 2026-08-29 triage's reset ladder short-circuited on a false "y" at stage A, so stages B–G (mouse/keypad/altscreen/stty/DECSTR resets) were never actually tested against real lag.
- Added `lag-sample` (fish function): stack-samples the lagging fish process plus the zellij server/client via `/usr/bin/sample` for 8s while the user types at the commandline. This directly names where the time goes (fish reader? highlighting/autosuggestion threads? zellij render loop?) instead of inferring it. Next occurrence: run `lag-sample` in the lagging shell, type junk at the prompt until done, then inspect `~/.local/state/lag-triage/sample-*.txt`. Follow with `unlag` (full reset ladder, never yet truly tested), then A/B toggles: `set -g fish_autosuggestion_enabled 0`, `fish_default_key_bindings`.

## 2026-08-29 (a root cause found and fixed — but not THE lag)

- **Root-caused and fixed the recurring post-TUI typing lag** (fish + Zellij + Ghostty) using a `lag-triage` capture from a live lagging shell plus a deterministic PTY reproduction (`presets/programs/lag-triage/upstream_repro.py`):
  - **Root cause chain**: (1) fish latches feature flags from its **startup environment**, before `config.fish` runs — so the existing `set -gx fish_features no-query-term` in `shellInit` never applied to the shell that set it, only to its children. (2) Zellij spawns pane shells via `default_shell` with no `fish_features` in the environment, so every pane's fish latched `query-term` **on** (the fish 4.8.1 default; the triage log from the lagging shell confirmed `query-term on` while `$fish_features` was correctly set to `no-query-term`). (3) With query-term on, fish sends OSC 11 + CPR (`\e[6n`) + DA1 (`\e[0c`) after **every** command and waits for replies relayed by Zellij. (4) Reproduced on fish 4.8.1: if the terminal fails to reply during just **one** such cycle — answering everything before and after — that fish process's interactive reader is **permanently degraded** (keystroke echo >3s, never recovers; ~35ms before). In production Zellij drops/mangles a relay during TUI teardown or heavy output (cf. zellij-org/zellij#5158), e.g. after `nh home switch`, nvim, jjui, yazi.
  - **Why every previous observation finally makes sense**: subshells and `exec fish` were never "resetting" anything — they *inherited* the exported `fish_features=no-query-term` from config.fish, latched query-term off at startup, and were therefore **immune**. The parent zellij-spawned shell never had the variable at startup and stayed vulnerable. Raw keystroke capture in the lagging pane showed instant plain bytes (input path fine) and no stuck terminal modes — the damage was inside the fish process, exactly as the repro shows.
  - **Fix**: `zellij.nix` now spawns panes through a `fish-no-query-term` wrapper (`export fish_features=no-query-term; exec fish`), so the feature is latched off in every pane shell. Verified: interactive fish through the built wrapper with the real config reports `query-term off`; the PTY repro with `no-query-term` in the environment shows ~35ms echo through all failure phases.
  - **Correction** to the earlier 2026-08-29 entry: `query-term` does **not** default to off in fish 4.8.1 — it defaults on; it only *appeared* off in non-interactive checks because the user config's `set -gx` takes effect for `fish -c` (no reader latch) but not for interactive shells.
  - Upstream: fish-shell should bound the reader's wait for query replies instead of degrading permanently (repro script kept at `presets/programs/lag-triage/upstream_repro.py` for filing); Zellij's reply relaying is the trigger (zellij-org/zellij#5158).
  - `lag-triage` now checks `status features` and calls out `query-term on` as the known root cause, and warns that its `read`-prompt typing tests may not exhibit main-commandline lag (which produced a false "fixed by stage A" in the first capture).

## 2026-08-29 (later)

- Added a diagnostic toolkit (`lag-triage` / `unlag` fish functions + `term-probe` binary, `presets/programs/lag-triage/`) for the still-recurring post-TUI typing lag in fish + Zellij + Ghostty, instead of another blind fix. Findings that motivated it:
  - All three prior fixes were either no-ops or insufficient: `fish_features = no-query-term` is a **no-op** because `query-term` already defaults to *off* in fish 4.8.1 (verified with `status features`); disabling Ghostty's fish integration inside Zellij and setting `support_kitty_keyboard_protocol = false` did not stop recurrence.
  - PTY captures of fish 4.8.1 (`TERM=xterm-256color`, with and without `$ZELLIJ`) show fish never writes Kitty keyboard sequences to the wire — it uses modifyOtherKeys (`\e[>4;1m`), application keypad (`\e=`), bracketed paste (`?2004`), and color-theme reporting (`?2031`), enabling them at every prompt and disabling them before every external command. Crucially, a fresh subshell's startup bytes are identical to the parent's post-command re-enable bytes, so "a subshell fixes the lag" cannot be explained by a simple terminal-state reset — leaving two competing hypotheses that only live capture can separate: (1) fish-internal reader state poisoned by stray/partial escape bytes (e.g. leaked from a closing floating pane), cleared only by a new fish process; (2) Zellij/Ghostty-level stuck state (Zellij 0.45's `StdinAnsiParser` is already a proven source of input delays — see the Alt-Shift-P fix below).
  - Also note: the floating-pane TUIs (jjui via Alt-Shift-J, yazi via Alt-Shift-Y, scrollback editor) run in their own panes and never pass through the shell's fish process at all, while `nvim` runs inside the shell pane — the triage log records which path preceded the lag.
  - **Next occurrence: run `lag-triage` in the lagging shell BEFORE starting a new shell.** It snapshots the environment, queries pane terminal state (kitty flags, modifyOtherKeys, DEC modes, DA1 round-trip latency), captures raw keystroke bytes+timing bypassing fish, then applies staged resets (kitty pop/clear, modifyOtherKeys off, keypad/cursor, mouse/focus/sync, altscreen, stty, DECSTR) — the stage that cures it names the stuck layer. Logs to `~/.local/state/lag-triage/` for an upstream issue. `unlag` is the one-shot convenience version (if `unlag` never helps but `exec fish` does, the bug is fish-internal).

## 2026-08-29

- Fixed 1.5-second latency when pressing `Alt-Shift-P` to trigger `zellij-session` in Zellij 0.45.0 + Ghostty:
  - **Root Cause**: Zellij 0.45.0 introduced `StdinAnsiParser` (`zellij-client/src/stdin_ansi_parser.rs`) using `termwiz::InputParser` to parse ANSI control strings (OSCs, CSIs, DCSs) arriving on stdin. When pressing `Alt-Shift-P` (Option-Shift-P) with `support_kitty_keyboard_protocol = false`, Ghostty sent `\x1bP` (`ESC` + uppercase `P`). In ECMA-48 / VT100 standards, `ESC P` is the 7-bit ASCII representation of `DCS` (Device Control String). `StdinAnsiParser` buffered `\x1bP` waiting for a DCS string payload and string terminator (`ST` / `\x1b\`), hitting a ~1.5-second escape timeout before flushing `\x1bP` as residue to the keyboard handler.
  - **Fix**: Added `alt+shift+p=text:\x1b[112;4u` and `super+shift+p=text:\x1b[112;4u` in `ghostty.nix` to send the explicit CSI-u sequence for `Alt+Shift+p` (`'p'` with modifier 4 = `ALT | SHIFT`). `StdinAnsiParser` immediately recognizes `\x1b[112;4u` as non-DCS input and passes it straight to the keyboard handler with 0ms latency.

## 2026-08-26

- Fixed macOS shortcuts (`Cmd+T`, `Ctrl+Tab`, `Cmd+Shift+]`, `Cmd+Shift+[`, `Cmd+K`, `Cmd+Shift+E`) in Zellij + Ghostty after disabling the Kitty keyboard protocol:
  - Mapped Ghostty keybindings (`super+t`, `super+shift+]`, `super+shift+[`, `ctrl+tab`, `ctrl+shift+tab`, `super+k`, `super+shift+e`) to send standard `Alt` (`ESC`-prefix) text sequences (`\x1bt`, `\x1b}`, `\x1b{`, `\x1bK`, `\x1bE`).
  - Added matching `Alt` keybindings (`Alt t`, `Alt ]`, `Alt }`, `Alt [`, `Alt {`, `Alt Shift k`, `Alt Shift e`) in `zellij.nix` for tab creation, tab navigation, scroll mode, and scrollback editing. Symbols like `]` and `}` are parsed by Zellij's termwiz input engine as distinct character codes (`'}'` vs `']'`), so binding both `Alt }` and `Alt Shift ]` ensures `\x1b}` triggers tab navigation correctly.
  - Keeps Kitty keyboard protocol disabled in Zellij (`support_kitty_keyboard_protocol = false`) so no CSI-u flags leak into Fish shell, guaranteeing zero post-TUI typing lag while restoring all shortcuts.

- Fixed persistent Fish typing lag after long TUI sessions (Neovim, jjui, Yazi) inside Zellij + Ghostty, which the `no-query-term` / Ghostty-integration fixes from 2026-08-25 did not resolve:
  - Verified on Fish 4.8.1 that the `query-term` feature already defaults to `off`, so exporting `fish_features = no-query-term` is a no-op on this Fish version — it isn't the cause of (or fix for) this class of lag.
  - Set `support_kitty_keyboard_protocol = false` in `zellij.nix`. Zellij and Ghostty have several open upstream bugs (zellij-org/zellij#3887, #3723, #4178) where the Kitty keyboard protocol's enhancement-flag stack is left in an elevated state after a full-screen TUI exits without properly popping it. Every subsequent keystroke then arrives as a CSI-u sequence that Fish must wait out an escape-disambiguation timeout to parse, which reads as typing lag that worsens the longer the TUI session ran, and persists until the pane's protocol state resets (e.g. a fresh shell/pane). Disabling the protocol support in Zellij avoids the whole bug class; trades off precise modifier reporting (e.g. distinguishing Ctrl+Shift+key) for TUIs running inside Zellij panes, which this setup doesn't otherwise depend on (Shift+Enter is handled via a literal Ghostty `text:` keybind, not the Kitty protocol).

## 2026-08-25

- Fixed Nix evaluation warnings for `stdenv` deprecation and `gemini-cli`:
  - Replaced deprecated `stdenv.isLinux` and `stdenv.isDarwin` checks across module presets and package definitions with `stdenv.hostPlatform.isLinux` and `stdenv.hostPlatform.isDarwin`.
  - Replaced deprecated `pkgs.gemini-cli` with `pkgs.antigravity-cli` (and updated binary invocation to `agy`) in `experimental.nix` profile and `daily-summary.nix` launchd service.

## 2026-08-25

- Fixed multi-second hang and permanent typing latency in Fish after exiting TUIs inside Zellij and Ghostty:
  - Exported `fish_features = "no-query-term"` in `home.sessionVariables` and added `set -gx fish_features no-query-term` to Fish's top-level `shellInit`. Previous attempt (`set -a fish_features no-query-term` in `interactiveShellInit`) set a local variable inside an anonymous initialization function block that went out of scope immediately after startup. Furthermore, Fish reads `fish_features` at binary launch before interactive init functions run. Without `no-query-term` exported prior to Fish startup, Fish attempted terminal feature queries (Primary Device Attributes `DA1` / `\e[?c` and termcap) whenever a TUI (e.g. Neovim, Lazygit, Yazi) exited and returned control to Fish. Zellij drops or delays DA1 response sequences, causing Fish to block on a multi-second stdin timeout, followed by severe input reader desynchronization and typing latency on every subsequent keystroke.
  - Disabled `programs.ghostty.enableFishIntegration` and conditionally sourced Ghostty's shell integration script in `shellInit` only when NOT running inside a multiplexer (`not set -q ZELLIJ` and `not set -q TMUX`). Sourcing Ghostty's shell integration inside Zellij sent duplicate and conflicting OSC 133 prompt markers and DECSCUSR cursor escape sequences to Zellij's PTY parser.

## 2026-08-16

- Fixed Zellij new tab directory tracking by adding `__fish_update_cwd_osc` override in `presets/programs/zellij.nix`. Fish's default OSC 7 sequence includes `$hostname`, which on macOS or dynamic network environments evaluates to `Noah-MacBook-Pro.local` or a domain suffix. Zellij compares the OSC 7 hostname against its system hostname (`Noah-MacBook-Pro`), finds a mismatch, and silently ignores the CWD update, leaving new tabs stuck in a previous directory or session default. Overriding `__fish_update_cwd_osc` to send `file://<PWD>` (empty hostname) ensures Zellij always updates its cached CWD on every `cd` and prompt render.
- Fixed Firefox "profile cannot be loaded" error on macOS by removing `home.file."Library/Application Support/Firefox/installs.ini"`. Hardcoding an installation hash in `installs.ini` broke whenever Firefox was updated or rebuilt in the Nix store because the nix store path changed, causing Firefox to compute a new installation hash, fail to match or write to the read-only `installs.ini` symlink, and error out. Firefox on macOS uses `profiles.ini` (managed by Home Manager) and `MOZ_LEGACY_PROFILES=1` (exported by nixpkgs' launcher wrapper).

## 2026-08-03

- Added `presets/security/corporate-ca.nix` (nix-darwin) and enabled it on the
  `lookingglass` host to trust a corporate TLS-intercepting proxy's root CA.
  Behind the corp network, Nix fetches failed with `SSL peer certificate ...
  self-signed certificate in certificate chain (19)` because Nix's stock Mozilla
  CA bundle doesn't contain the interception root. The module appends the cert
  to `security.pki.certificateFiles`, which rebuilds
  `/etc/ssl/certs/ca-certificates.crt` (read by both the Nix daemon and, via
  `NIX_SSL_CERT_FILE`, client-side flake fetches).

  The cert is kept **out of this public repo** and referenced by absolute path.
  It is passed as a string (not a Nix path literal) so pure flake evaluation
  doesn't read it at eval time, and it lives at a root-owned, world-readable
  path because the unprivileged `nixbld` build user cannot traverse `$HOME`
  (mode `0750`) to read it at build time.

  One-time setup on a machine behind the proxy:

  ```sh
  # 1. Extract the self-signed corporate root from any TLS connection it MITMs
  #    (the last cert in the chain, subject == issuer). Any HTTPS host works:
  echo | openssl s_client -connect example.com:443 -servername example.com \
    -showcerts 2>/dev/null \
    | awk '/BEGIN CERT/{c++} c==2' > /tmp/CorpCA.pem
  openssl x509 -in /tmp/CorpCA.pem -noout -subject -issuer   # sanity check

  # 2. Install to the root-owned path the config points at:
  sudo install -d -m 0755 -o root -g wheel /etc/ssl/corp-ca
  sudo install -m 0644 -o root -g wheel /tmp/CorpCA.pem \
    /etc/ssl/corp-ca/CorpCA.pem

  # 3. Bootstrap the first rebuild (which must fetch inputs over the proxy)
  #    with a combined bundle, then it's permanent:
  cat /etc/ssl/certs/ca-certificates.crt /etc/ssl/corp-ca/CorpCA.pem \
    > /tmp/combined-ca.crt
  NIX_SSL_CERT_FILE=/tmp/combined-ca.crt nh darwin switch . --configuration lookingglass
  ```

- Fixed the `zellij-session` fish function in `presets/programs/zellij.nix`
  truncating the session name (derived from the target directory basename)
  to 20 characters. Zellij names each session's Unix-domain IPC socket
  `$TMPDIR/zellij-<uid>/<version>/<name>`, and on macOS the socket path is
  capped at 103 bytes. The `/var/folders/...` `$TMPDIR` prefix consumes ~79
  of those, leaving only ~24 chars for the name, so switching into directories
  with long basenames overflowed the socket path. Because `switch-session`
  had already detached from the current session by the time the new one failed
  to bind, the failure took down the entire terminal instead of erroring
  gracefully.

## 2026-09-06

- Configured Grafana OIDC authentication via Pocket ID in `platforms/nixos/modules/nmasur/presets/services/grafana/grafana.nix`.
- Enabled `auth.oauth_allow_insecure_email_lookup = true` in Grafana settings to allow linking an incoming OAuth login to an existing Grafana user account with the same email.

## 2026-07-25

- Added jjui config generation to `jujutsu.nix` in Home Manager to include custom GitHub ruleset bypass commands (`ctrl+b` and `ctrl+shift+b`).
- Added `overlays/cheetah3.nix` to disable `pythonMetadataCheckPhase` for `cheetah3`.
  This fixes an issue where the NixOS rebuild fails for `sabnzbd` due to `importlib.metadata.PackageNotFoundError: No package metadata was found for cheetah3` during the Python package evaluation in `nixos-unstable`.

## 2026-07-20

- Added `overlays/paho-mqtt.nix` to disable paho-mqtt's flaky, socket-based
  test suite. Its `checkPhase` hangs in the Nix sandbox and times out with a
  `KeyboardInterrupt` after ~150s, which was breaking the `flame` rebuild
  (paho-mqtt is pulled in transitively, e.g. via mealie). The override is
  applied through `pythonPackagesExtensions` so it covers every Python
  package set.

## 2026-11-15

- Disabled `volnoti` by default in the `linux-gui` home-manager profile.
  It builds against `gtk2`, which nixpkgs now marks as broken, so evaluating
  any Linux GUI host (e.g. `staff`) failed and the weekly flake.lock update PR
  was auto-closed. The volume indicator is not essential; the preset and
  package are left in place (`pkgs/applications/misc/volnoti`) if it is
  re-enabled or replaced later.

## 2026-11-16

- Added `photosLocal = "photos-local.masu.rs"` hostname in `flake.nix` and configured Immich (`platforms/nixos/modules/nmasur/presets/services/immich/immich.nix`) to serve both `photos.masu.rs` and `photos-local.masu.rs` through Caddy with automatic ACME DNS-01 TLS certificates.
- Added `nmasur.presets.services.cloudflare.dnsRecords` option and `cloudflare-dns-records` systemd service in `platforms/nixos/modules/nmasur/presets/services/cloudflare/cloudflare.nix` to manage static non-proxied Cloudflare A records, pointing `photos-local.masu.rs` to `192.168.1.218`.


## 2026-11-21

- Removed `nmasur.volnoti` from `environment.systemPackages` in the NixOS
  `pipewire` preset. The earlier fix only disabled the home-manager
  `volnoti` service, but this preset still installed the package system-wide,
  so `gtk2` was still being evaluated (via `man-paths`) and the flake.lock
  update check kept failing on `nixosConfigurations.staff`.
- Worked around nixpkgs marking `clevercsv` as broken (it requires
  `chardet < 6`, unstable ships 6.x), which failed the flake check via
  `mathesar` (`pkgs/mathesar/package.nix`). Pinning `clevercsv` itself from
  `nixpkgs-stable` does not work (nixpkgs rejects mixing Python derivations
  built from different package sets), so `clevercsv` in mathesar's Python set
  is now built against a local `chardet` 5.2.0 instead. The override is scoped
  to `clevercsv`: replacing `chardet` for the whole set changes `django`'s
  inputs and puts two `django`s in the env. Remove once clevercsv supports
  chardet 6.
- Removed the `chardet5` workaround for `clevercsv` in `pkgs/mathesar/package.nix`.
  nixpkgs now builds `clevercsv` against `chardet_5` itself, so our
  `.override { chardet = ... }` failed the flake check with "called with
  unexpected argument 'chardet'". Only the `doCheck = false` override remains.

## 2026-12-06

- Firefox on macOS now comes from the Homebrew cask (`cask "firefox"`)
  instead of nixpkgs. macOS 27 App Data Protection
  (`kTCCServiceSystemPolicyAppDataDetailed`) only lets the Mozilla-signed
  `org.mozilla.firefox` bundle access `~/Library/Application Support/Firefox`.
  The nixpkgs build is `org.nixos.firefox` with an ad-hoc signature, so it got
  `EPERM` on its profile and looped on the profile chooser. On Darwin,
  `programs.firefox.package` is now `null`, so Home Manager still manages
  `profiles.ini`, `user.js`, extensions and the CSS files without touching the
  app bundle, and `configPath` stays at `Library/Application Support/Firefox`
  (no profile migration). The Dock (home-manager and nix-darwin modules) and the
  Hammerspoon launcher now open `/Applications/Firefox.app` instead of
  `pkgs.firefox-unwrapped`. Linux still uses `pkgs.firefox`.
- Removed `pkgs.ice-bar` from
  `platforms/home-manager/modules/nmasur/presets/services/menubar.nix`.
  macOS 27 rebuilt the menu bar around `MenuBarAgent` (`NSSceneStatusItem`)
  without per-item `CGWindow` entries, breaking Ice 0.11.12 (missing control
  item for hidden section, unresponsive controls, and empty icon list). Relying
  on macOS 27's built-in menu bar hiding instead.

## 2026-12-08

- Switched macOS Home Manager app installation from `targets.darwin.linkApps`
  to `targets.darwin.copyApps` in
  `platforms/home-manager/modules/nmasur/profiles/darwin-base.nix`. Because
  `lookingglass` has `home.stateVersion = "23.05"`, Home Manager defaulted to
  symlinking `~/Applications/Home Manager Apps` into `/nix/store`, leaving GUI
  apps (including `mpv.app`) invisible to Spotlight, the macOS 27 Applications
  list, and Finder's "Open With". `copyApps` rsyncs real `.app` bundles with
  current timestamps into `~/Applications/Home Manager Apps`.

## 2026-12-12

- Disabled `pkgs/applications/misc/volnoti/package.nix` in the overlay (returns
  `null`) so it is not exported under `packages.<system>.volnoti`. Even after
  disabling `volnoti` in `linux-gui` and removing it from `pipewire`, `nix flake
  check` still evaluated all packages in `pkgs.nmasur` and failed on `gtk2`.
- Added `"keybase-gui-6.6.3"` to `config.permittedInsecurePackages` in
  `lib/default.nix` so updated `nixpkgs` evaluates `staff`/`tempest` image
  generators and `homeConfigurations`.
- Fixed `flame-qcow` and `flame-aws` image generators (`lib/default.nix` and
  `platforms/generators/aws/default.nix`) by forcing `fileSystems."/".device`
  for `qcow-efi` (due to `disko` no longer using `mkDefault`) and forcing
  `boot.loader.grub.efiInstallAsRemovable = false` when `efiSupport` is forced
  off for AWS images.

- Added `nmasur.presets.programs.rex` (home-manager) which enables
  `programs.rex` from the Rex flake's home-manager module, and turned it on in
  the `darwin-base` profile. Only `programs.rex` is enabled on macOS; the Rex
  app runs the server there and `services.rex` stops the build with an error.
- Added the `rex-app@snapshot` Homebrew cask to the `homebrew` preset. The Nix
  package only ships the `rex` CLI; the macOS app (which runs the server) is
  distributed as a cask. The snapshot cask (1.0.1) matches the Nix CLI version
  and conflicts with the stable `rex-app` cask (1.0.0).
- Replaced home-manager's zellij fish auto-start (`enableFishIntegration`) with
  an equivalent `programs.fish.interactiveShellInit` in the `zellij` preset that
  is skipped when `TERM=xterm-rex`. Rex is itself a multiplexer, and the nested
  auto-start failed with "Please specify the session to attach to". Ghostty
  still launches zellij via `initial-command`, and bash/zsh integration is
  unchanged.
- Also skip the zellij fish auto-start when `REX_BLOCK` is set. On flame the
  personal Rex server (auto-started over ssh) lacked the `xterm-rex` terminfo in
  its `TERMINFO_DIRS`, so its terminals got `TERM=xterm-256color` and the
  `TERM`-only guard never matched.

## 2026-12-13

- Hammerspoon Launcher spoon: the `return` key now launches/focuses
  `/Applications/Rex.app` (Homebrew cask) instead of Ghostty. The Ghostty line is
  kept as a comment so the `@ghostty@` substitution in `hammerspoon/default.nix`
  stays used.

- Rex: added an `alt+shift+w` `gh_run_watch` action (split pane running
  `gh run watch`, wrapped in `noti` when enabled), mirroring the zellij binding.
  Factored the focused-pane cwd and PATH handling into helpers shared with
  `jjui_float`.

## 2026-12-18

- Rex: moved "Go to Directory" (`pane.go_to_directory`) from `cmd+shift+g` to
  `alt+shift+p`, unbinding the default so `cmd+shift+g` is free for Gitify.

## 2026-12-19

- macOS: Tailscale client for connecting outbound to Rex remotes, via nix-darwin `services.tailscale` (new preset `nmasur.presets.services.tailscale`, enabled on lookingglass). First tried the `tailscale-app` Homebrew cask, but the GUI app's network system extension is forbidden by the work Mac's MDM policy (`OSSystemExtensionErrorForbiddenBySystemPolicy`), and its `/usr/local/bin/tailscale` wrapper hung `tailscale completion fish`, freezing fish. Cask removed; the `tailscaled` daemon needs no system extension. Sign in once with `sudo tailscale up`.

## 2026-12-20

- **`pkgs/mathesar/package.nix`**: Fixed `flame` build failure (`python3.13-clevercsv-0.8.5` marked broken in nixpkgs when built against default `chardet >= 6`). Overrode `clevercsv` in mathesar's Python package set with `chardet = pyfinal.chardet_5`, guarded by `meta.broken`, `(lib.functionArgs pyprev.clevercsv.override) ? chardet`, and `pyfinal ? chardet_5` so future nixpkgs changes (wiring `chardet_5` directly or updating `clevercsv` for `chardet` 6) don't break evaluation.
- **`platforms/nixos/modules/nmasur/presets/services/stalwart.nix`**: Set `services.stalwart.package = pkgs.stalwart_0_15` while `pkgs.stalwart` is a `warnAlias` in nixpkgs (0.16+ replaced `webadmin` with `webui` and is not yet supported by `services.stalwart`), falling back to `pkgs.stalwart` once a real by-name `stalwart` package is restored.
- **`platforms/nixos/modules/nmasur/presets/services/hister.nix`**: Migrated `services.hister` to `services.nogon` following the upstream rename (`stateVersion < "27.11"` preserves the existing `hister` user/group and `/var/lib/hister` state directory).
- **`platforms/nixos/modules/nmasur/presets/services/stalwart.nix`**: Upgraded Stalwart from `0.15.5` (`pkgs.stalwart_0_15`) to `1.2.4` (`pkgs.stalwart_1`) with a declarative `config.json` datastore (`/var/lib/stalwart/db`) and an automated `stalwart-setup.service` oneshot unit. Because nixpkgs' built-in `services.stalwart` module still targets 0.15.x TOML + `webadmin`, `stalwart-setup.service` performs the two-stage offline migration (`0.15.5` -> `0.16.27` via `migrate_v016` + `stalwart-cli apply`, then `0.16.27` -> `1.2.4` via `stalwart-migrate run --final --verify-full`) while mounting `/var/lib/stalwart-mail` read-only and preserving `/var/lib/stalwart/v015-backup-db`. It also reconciles the localhost HTTP listener, stdout tracer, local Nix store `webui.zip` / `spam-filter-rules.json.gz` symlinks under `/run/stalwart`, `STALWART_PUBLIC_URL = "https://contacts.masu.rs"`, and the `admin@noahmasur.com` account, plus adds a Caddy RFC 7538 `308` redirect from legacy bare-username DAV paths (`/dav/card/<user>/...`) to `/dav/card/<user>%40noahmasur.com/...` so existing CardDAV clients continue syncing without reconfiguration.
- **`platforms/nixos/modules/nmasur/presets/services/nix-autoupgrade.nix`**: Fixed `system.autoUpgrade.flake` default from invalid `git+ssh://git@github.com:nmasur/dotfiles` (colon after host caused Nix to parse it as a local path `"/git+ssh:/git@github.com:nmasur/dotfiles"` and fail daily) to `github:nmasur/dotfiles`.
- **`pkgs/delivr-api/package.nix` + `pkgs/delivr-web/package.nix`**: Packaged Delivr API (`v1.0.5`) and Delivr Web (`v1.0.7`) natively with Bun (using fixed-output `node_modules` derivations and `makeBinaryWrapper`) so Delivr runs without Docker on `aarch64-linux`.
- **`platforms/nixos/modules/nmasur/presets/services/delivr/` + `flake.nix` + `platforms/nixos/modules/nmasur/profiles/communications.nix`**: Added `hostnames.webmail = "mail.${baseName}"` (`mail.masu.rs`), added the `nmasur.presets.services.delivr` NixOS preset (with `delivr-api` and `delivr-web` systemd services, age-encrypted `DLA_ENCRYPTION_KEY`, single-domain Caddy routing with `/api/*` stripped to the API and `/*` to the web client, Cloudflare DDNS registration, and Restic backup of `/var/lib/delivr`), and enabled it in `nmasur.profiles.communications` for `flame`.




- llm-development: replaced `pkgs.pi-coding-agent` with `programs.pi-coding-agent` and added extensions (billion-context, pi-mcp-adapter, pi-subagents, pi-web-access, pi-claude-bridge, @juicesharp/rpiv-ask-user-question; disabled built-in MCP).
