#!/usr/bin/env bash
# Single operator entrypoint for agent-dev.
#
# Flow, in order:
#   1. preflight      Terraform, uv and SOPS must already be on PATH, and the locked
#                     uv environment must already be synced (uv sync --project ansible
#                     --locked); nothing is installed or downloaded here
#   2. seed           regenerate and SHA256-verify the NoCloud seed ISO with the locked
#                     uv Python and pycdlib
#   3. terraform plan saved to build/agent-dev.tfplan with -input=false
#   4. decision       no changes -> continue; changes without --apply -> print the saved
#                     plan and stop for review; changes with --apply -> apply that saved
#                     plan (TTY required)
#   5. provision      tools/provision-agent-dev.sh bounded SSH wait, cloud-init status/
#                     schema, qemu-guest-agent assertion, then Ansible
#
# Safety: the plan is refused if it deletes or replaces any resource. This wrapper
# never passes -replace, never disables Proxmox protection or prevent_destroy, and
# never applies interactively without a TTY. The destructive three-apply replacement
# workflow is a separately reviewed operation and is deliberately not implemented here.
#
# Terraform apply is always a separately approved step: without --apply the wrapper
# stops after saving and printing the plan.
#
# Usage: tools/deploy-agent-dev.sh [--apply] [--replace-host-key]
#   --apply             apply the reviewed, saved, non-destructive plan
#   --replace-host-key  pass through to the readiness step for an approved rebuild
set -euo pipefail
umask 077

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
build_dir=$repo_root/build
plan_file=$build_dir/agent-dev.tfplan
plan_json=$build_dir/agent-dev.tfplan.json
seed_sidecar=$build_dir/agent-dev-seed.iso.sha256

apply=0
provision_args=()

for arg in "$@"; do
  case "$arg" in
    --apply) apply=1 ;;
    --replace-host-key) provision_args+=(--replace-host-key) ;;
    -h | --help)
      sed -n '2,27p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "error: unknown argument: $arg (see --help)" >&2
      exit 2
      ;;
  esac
done

if [ "$apply" -eq 1 ]; then
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    echo "error: --apply needs an interactive TTY for the Terraform confirmation" >&2
    exit 1
  fi
fi

require_cmd() {
  local name=$1 hint=$2
  if ! command -v "$name" >/dev/null 2>&1; then
    echo "error: $name not found on PATH; $hint" >&2
    exit 1
  fi
}

echo "== preflight controller dependencies (PATH applications and locked uv environment)"
require_cmd terraform "install Terraform 1.17.x with your OS package manager (README section 2)"
require_cmd uv "install uv with your OS package manager (README section 2)"
require_cmd sops "install SOPS 3.13.x with your OS package manager (README section 2)"

uv_python=(uv run --project "$repo_root/ansible" --locked --no-sync python)
if ! "${uv_python[@]}" -c 'import ansible, pycdlib' >/dev/null 2>&1; then
  echo "error: Python dependencies are not synced; run: uv sync --project ansible --locked" >&2
  exit 1
fi

echo "== generate and verify the NoCloud seed ISO"
"${uv_python[@]}" "$repo_root/tools/make-cloud-init-seed.py"
sha256sum -c "$seed_sidecar"

mkdir -p "$build_dir"
rm -f "$plan_file" "$plan_json"

echo "== terraform plan (saved, non-destructive)"
plan_rc=0
"$repo_root/tools/terraform" plan \
  -input=false \
  -lock-timeout=60s \
  -out=../build/agent-dev.tfplan \
  -detailed-exitcode || plan_rc=$?

case "$plan_rc" in
  0)
    echo "== no Terraform changes"
    rm -f "$plan_file" "$plan_json"
    ;;
  2)
    echo "== Terraform changes detected"
    chmod 600 "$plan_file"

    "$repo_root/tools/terraform" show -json "$plan_file" >"$plan_json"
    chmod 600 "$plan_json"

    bad_changes=$("${uv_python[@]}" - "$plan_json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    plan = json.load(handle)

bad = []
for change in plan.get("resource_changes", []):
    actions = change.get("change", {}).get("actions", [])
    replace_paths = change.get("change", {}).get("replace_paths") or []
    if "delete" in actions or replace_paths:
        bad.append("{}: {}".format(change.get("address"), "+".join(actions)))
print("\n".join(bad))
PY
)
    if [ -n "$bad_changes" ]; then
      echo "error: the plan deletes or replaces resources; refusing to apply:" >&2
      printf '%s\n' "$bad_changes" | sed 's/^/  /' >&2
      echo "Use the separately reviewed replacement workflow instead." >&2
      exit 3
    fi

    if [ "$apply" -eq 0 ]; then
      echo "== review required: saved plan only, nothing applied"
      "$repo_root/tools/terraform" show -no-color "$plan_file"
      echo
      echo "Plan saved at: build/agent-dev.tfplan"
      echo "Re-run with --apply after review to apply this exact plan."
      exit 0
    fi

    echo "== applying the saved plan"
    "$repo_root/tools/terraform" apply -input=false -lock-timeout=60s ../build/agent-dev.tfplan
    rm -f "$plan_file" "$plan_json"
    ;;
  *)
    echo "error: terraform plan failed with exit code $plan_rc" >&2
    exit 1
    ;;
esac

echo "== readiness and Ansible provisioning"
"$repo_root/tools/provision-agent-dev.sh" "${provision_args[@]}"
