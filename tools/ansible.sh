#!/usr/bin/env bash
# Run the project-locked Ansible against the committed agent-dev inventory.
#
# This is the day-2 entrypoint. The full first-deploy sequence (controller
# bootstrap, saved Terraform plan, readiness, then this playbook) is orchestrated
# by tools/deploy-agent-dev.sh; this script still runs on its own when asked.
#
# SOPS_AGE_KEY_FILE and the collection path are set here so the playbook's
# community.sops lookup works without any operator shell configuration.
# The default playbook converges the guest; set ANSIBLE_PLAYBOOK to run the
# read-only verification playbooks explicitly.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
playbook=${ANSIBLE_PLAYBOOK:-ansible/playbooks/agent-dev.yml}

export UV_CACHE_DIR=$repo_root/.tools/uv-cache
export UV_PROJECT_ENVIRONMENT=$repo_root/.tools/venv-ansible
export ANSIBLE_CONFIG=$repo_root/ansible/ansible.cfg
export ANSIBLE_COLLECTIONS_PATH=$repo_root/.tools/ansible/collections
export SOPS_AGE_KEY_FILE=$repo_root/secrets/private/age-key.txt
export PATH=$repo_root/.tools/bin:$PATH

cd "$repo_root"
exec uv run --project ansible --locked ansible-playbook \
  -i inventory/agent-dev.json \
  "$playbook" \
  "$@"
