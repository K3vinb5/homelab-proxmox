#!/usr/bin/env bash
# Run the project-locked Ansible against the committed agent-dev inventory.
#
# This is the day-2 entrypoint. The full first-deploy sequence (saved Terraform
# plan, readiness, then this playbook) is orchestrated by tools/deploy-agent-dev.sh;
# this script still runs on its own when asked.
#
# SOPS is read on the desktop by tools/with-secrets.sh and the decrypted values are
# placed only in the controller process environment. Ansible itself never decrypts
# anything and never sees a collection outside the locked uv environment.
#
# Nothing is installed or downloaded here. The uv project environment
# (ansible/.venv) must already be synced; use `uv sync --project ansible --locked`.
# --no-sync makes a missing environment fail instead of triggering a download.
#
# The default playbook converges the guest; set ANSIBLE_PLAYBOOK to run the
# read-only verification playbooks explicitly.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
playbook=${ANSIBLE_PLAYBOOK:-ansible/playbooks/agent-dev.yml}

export ANSIBLE_CONFIG=$repo_root/ansible/ansible.cfg

if ! command -v uv >/dev/null 2>&1; then
  echo "error: uv not found on PATH; install uv with your OS package manager" >&2
  exit 1
fi
if [ ! -x "$repo_root/ansible/.venv/bin/ansible-playbook" ]; then
  echo "error: Ansible dependencies are not synced; run: uv sync --project ansible --locked" >&2
  exit 1
fi

cd "$repo_root"
exec "$repo_root/tools/with-secrets.sh" \
  uv run --project ansible --locked --no-sync \
  ansible-playbook \
  -i inventory/agent-dev.json \
  "$playbook" \
  "$@"
