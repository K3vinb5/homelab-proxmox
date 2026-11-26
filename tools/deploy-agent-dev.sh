#!/usr/bin/env bash
# Single operator entrypoint for agent-dev.
#
# Flow, in order:
#   1. tools/bootstrap-tools.sh     locked controller tools, pinned SOPS, the
#                                  community.sops collection, and the NoCloud seed ISO
#   2. terraform plan              saved to build/agent-dev.tfplan with -input=false
#   3. decision                    no changes -> continue; changes without --apply ->
#                                  print the saved plan and stop for review; changes
#                                  with --apply -> apply that saved plan (TTY required)
#   4. tools/provision-agent-dev.sh bounded SSH wait, cloud-init status/schema,
#                                  qemu-guest-agent assertion, then Ansible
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

apply=0
provision_args=()

for arg in "$@"; do
  case "$arg" in
    --apply) apply=1 ;;
    --replace-host-key) provision_args+=(--replace-host-key) ;;
    -h | --help)
      sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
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

echo "== bootstrap controller tools and seed"
"$repo_root/tools/bootstrap-tools.sh"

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

    bad_changes=$(python3 - "$plan_json" <<'PY'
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
