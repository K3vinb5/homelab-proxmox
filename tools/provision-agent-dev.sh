#!/usr/bin/env bash
# Wait for the Terraform-created guest, prove the NoCloud seed booted correctly,
# then converge it with the committed Ansible playbook.
#
# Terraform apply remains a separate, explicitly reviewed step: this script never
# creates or destroys infrastructure. It performs no Terraform action at all.
#
# Host keys: the first connection trusts the LAN address on first use. Rebuilding
# the VM mints a new host key, so a rebuild requires --replace-host-key to drop
# the stale known_hosts entry explicitly.
#
# Usage: tools/provision-agent-dev.sh [--replace-host-key]
# Normally invoked by tools/deploy-agent-dev.sh after Terraform plan/apply.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
target_host=${TARGET_HOST:-192.168.1.211}
target_user=${TARGET_USER:-agent}
ssh_key=${SSH_KEY:-$repo_root/secrets/private/agent-dev_ed25519}
wait_seconds=${SSH_WAIT_SECONDS:-900}

replace_host_key=0
for arg in "$@"; do
  case "$arg" in
    --replace-host-key) replace_host_key=1 ;;
    -h | --help)
      sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "error: unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$ssh_key" ]; then
  echo "error: required SSH key missing: $ssh_key" >&2
  exit 1
fi
if [ "$(stat -c %a "$ssh_key")" != "600" ]; then
  echo "error: $ssh_key must be mode 0600" >&2
  exit 1
fi

ssh_opts=(
  -i "$ssh_key"
  -o IdentitiesOnly=yes
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
)

if [ "$replace_host_key" -eq 1 ]; then
  echo "== removing known_hosts entry for $target_host (approved rebuild)"
  ssh-keygen -R "$target_host" >/dev/null 2>&1 || true
fi

echo "== waiting up to ${wait_seconds}s for SSH on $target_user@$target_host"
deadline=$((SECONDS + wait_seconds))
until ssh "${ssh_opts[@]}" "$target_user@$target_host" true 2>/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "error: SSH did not become available within ${wait_seconds}s" >&2
    exit 1
  fi
  sleep 5
done
echo "ssh: reachable"

if ! ssh "${ssh_opts[@]}" "$target_user@$target_host" 'sudo -n true' 2>/dev/null; then
  echo "error: passwordless sudo for $target_user is not available" >&2
  exit 1
fi

echo "== cloud-init status --wait"
ssh "${ssh_opts[@]}" "$target_user@$target_host" 'sudo -n cloud-init status --wait'

echo "== cloud-init schema validation of the applied user-data"
ssh "${ssh_opts[@]}" "$target_user@$target_host" \
  'sudo -n cloud-init schema --config-file /var/lib/cloud/instance/user-data.txt'

echo "== qemu-guest-agent active"
ssh "${ssh_opts[@]}" "$target_user@$target_host" \
  'sudo -n systemctl is-active --quiet qemu-guest-agent && echo qemu-guest-agent: active'

echo "== converge with Ansible (lockfile and collection must already be bootstrapped)"
ANSIBLE_HOST_KEY_CHECKING=False "$repo_root/tools/ansible.sh"
