#!/usr/bin/env bash
# Bootstrap the already-created agent-dev VM: install its age identity, then switch it to
# the secrets-enabled `agent-dev` NixOS configuration.
#
# Run this only AFTER Terraform has created the VM from the first-boot image and the guest
# is reachable at 192.168.1.211. It changes guest state, so it is a deliberate, later step.
#
# The age identity travels over the SSH session's stdin into a root-only file. It is never
# an argument, never echoed, never written to a file on this machine other than the source
# identity under ~/.config/homelab-proxmox/age/.
#
# Host keys: the first connection uses StrictHostKeyChecking=accept-new (TOFU on the LAN,
# not verified host-key persistence). Rebuilding the VM mints a new host key, so a rebuild
# needs --replace-host-key to drop the stale entry for this address explicitly.
#
# Usage: tools/bootstrap-agent-dev.sh [--replace-host-key]
#   --replace-host-key  remove the existing known_hosts entry for the target first
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
nix_bin=${NIX_BIN:-/home/kevin/.local/share/homelab-proxmox/nix-portable/bin/nix}
target_host=${TARGET_HOST:-192.168.1.211}
target_user=${TARGET_USER:-agent}
ssh_key=${SSH_KEY:-$HOME/.ssh/homelab_agent_dev_ed25519}
age_key=${AGE_KEY:-$HOME/.config/homelab-proxmox/age/agent-dev.txt}
wait_seconds=${SSH_WAIT_SECONDS:-300}

replace_host_key=0
for arg in "$@"; do
  case "$arg" in
    --replace-host-key) replace_host_key=1 ;;
    -h | --help)
      sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "error: unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

for f in "$ssh_key" "$age_key"; do
  if [ ! -f "$f" ]; then
    echo "error: required file missing: $f" >&2
    exit 1
  fi
done
if [ "$(stat -c %a "$age_key")" != "600" ]; then
  echo "error: $age_key must be mode 0600" >&2
  exit 1
fi

ssh_opts=(
  -i "$ssh_key"
  -o IdentitiesOnly=yes
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
)
export NIX_SSHOPTS="-i $ssh_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"

if [ "$replace_host_key" -eq 1 ]; then
  echo "== removing known_hosts entry for $target_host (approved rebuild)"
  ssh-keygen -R "$target_host" >/dev/null 2>&1 || true
fi

echo "== waiting for SSH on $target_user@$target_host (up to ${wait_seconds}s)"
deadline=$((SECONDS + wait_seconds))
until ssh "${ssh_opts[@]}" "$target_user@$target_host" true 2>/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "error: SSH did not become available within ${wait_seconds}s" >&2
    exit 1
  fi
  sleep 5
done
echo "ssh: reachable"

# Remote preconditions: passwordless sudo and key-only login are already established.
if ! ssh "${ssh_opts[@]}" "$target_user@$target_host" 'sudo -n true' 2>/dev/null; then
  echo "error: passwordless sudo for $target_user is not available" >&2
  exit 1
fi

echo "== installing age identity into /var/lib/sops-nix/key.txt over SSH stdin"
if ! ssh "${ssh_opts[@]}" "$target_user@$target_host" \
  "sudo -- sh -c 'umask 077; mkdir -p /var/lib/sops-nix; cat > /var/lib/sops-nix/key.txt; chown root:root /var/lib/sops-nix/key.txt; chmod 600 /var/lib/sops-nix/key.txt'" \
  <"$age_key"; then
  echo "error: could not install the age identity" >&2
  exit 1
fi

echo -n "key file metadata: "
ssh "${ssh_opts[@]}" "$target_user@$target_host" \
  "sudo -- stat -c '%a %U:%G %s bytes' /var/lib/sops-nix/key.txt"

echo "== switching to agent-dev (secret-dependent services activate here)"
cd "$repo_root"
# The pinned toolchain provides nixos-rebuild-ng, whose remote-privilege flag is
# `--elevate sudo` (the classic `--use-remote-sudo` flag does not exist in this version).
NP_RUNTIME=${NP_RUNTIME:-proot} "$nix_bin" nix develop \
  --extra-experimental-features 'nix-command flakes' \
  --command nixos-rebuild switch \
  --flake ".#agent-dev" \
  --target-host "$target_user@$target_host" \
  --elevate sudo
