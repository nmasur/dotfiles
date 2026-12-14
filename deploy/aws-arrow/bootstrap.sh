#!/bin/bash
# EC2 user-data for arrow: Amazon Linux 2023 + Nix + standalone home-manager.
# Rendered by Terraform templatefile(): use a doubled dollar sign for literal
# shell brace expansions.
# Runs once as root on first boot. Log: /var/log/arrow-bootstrap.log

set -euxo pipefail
exec > >(tee -a /var/log/arrow-bootstrap.log) 2>&1

USERNAME="${username}"
FLAKE="${flake}"

# Basic tools the bootstrap (and nix flakes from git) need
dnf install -y git tar xz

# User with passwordless sudo (AL2023 has no doas)
if ! id "$USERNAME" >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash "$USERNAME"
fi
echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" >"/etc/sudoers.d/90-$USERNAME"
chmod 0440 "/etc/sudoers.d/90-$USERNAME"

# Permanent SSH keys (in addition to the temporary key the SSM proxy adds)
USER_HOME="$(getent passwd "$USERNAME" | cut -d: -f6)"
install -d -m 0700 -o "$USERNAME" -g "$USERNAME" "$USER_HOME/.ssh"
cat >"$USER_HOME/.ssh/authorized_keys" <<'KEYS'
${authorized_keys}
KEYS
chown "$USERNAME:$USERNAME" "$USER_HOME/.ssh/authorized_keys"
chmod 0600 "$USER_HOME/.ssh/authorized_keys"

# Nix (Determinate installer: multi-user daemon, flakes enabled)
if [ ! -e /nix/var/nix/profiles/default/bin/nix ]; then
  curl --proto '=https' --tlsv1.2 -sSfL https://install.determinate.systems/nix |
    sh -s -- install --no-confirm
fi
NIX=/nix/var/nix/profiles/default/bin/nix

# Keep the user's systemd manager running without a login, so the Rex server
# (a systemd user service) survives disconnects, and so home-manager can
# start user services during activation below.
loginctl enable-linger "$USERNAME"
USER_UID="$(id -u "$USERNAME")"
for _ in $(seq 1 60); do
  [ -S "/run/user/$USER_UID/bus" ] && break
  sleep 1
done

# Activate home-manager, using the version pinned in the dotfiles flake.
# -b backup moves aside the skeleton .bashrc/.bash_profile from useradd.
sudo -u "$USERNAME" -H env \
  XDG_RUNTIME_DIR="/run/user/$USER_UID" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
  PATH="/nix/var/nix/profiles/default/bin:$PATH" \
  "$NIX" run --inputs-from "$${FLAKE%%#*}" home-manager -- \
  switch --flake "$FLAKE" -b backup

# Make fish (from the user's Nix profile) the login shell
FISH="/home/$USERNAME/.nix-profile/bin/fish"
if [ -x "$FISH" ]; then
  grep -qxF "$FISH" /etc/shells || echo "$FISH" >>/etc/shells
  usermod --shell "$FISH" "$USERNAME"
fi

echo "arrow bootstrap complete"
