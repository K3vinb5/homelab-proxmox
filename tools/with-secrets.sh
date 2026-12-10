#!/usr/bin/env bash
# Run a command with decrypted SOPS values in its environment without logging them.
#
# Every argument is shell-quoted with printf %q before being handed to
# `sops exec-env`, which executes a command string. Decrypted values are never
# printed, written to disk, or passed through this script's own stdout/stderr.
#
# Usage: tools/with-secrets.sh <command> [args...]
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
age_key=$repo_root/secrets/private/age-key.txt
secrets_file=$repo_root/secrets/secrets.json

if [ "$#" -eq 0 ]; then
  echo "error: usage: $0 <command> [args...]" >&2
  exit 2
fi

if ! sops_bin=$(command -v sops); then
  echo "error: sops not found on PATH; install SOPS 3.13.x with your OS package manager" >&2
  exit 1
fi

if [ ! -f "$age_key" ]; then
  echo "error: required file missing: $age_key (restore secrets/private/ from your offline backup)" >&2
  exit 1
fi
if [ ! -f "$secrets_file" ]; then
  echo "error: required file missing: $secrets_file (restore the tracked SOPS ciphertext)" >&2
  exit 1
fi
if [ "$(stat -c %a "$age_key")" != "600" ]; then
  echo "error: $age_key must be mode 0600" >&2
  exit 1
fi

command_string=$(printf '%q ' "$@")

cd "$repo_root"
exec env "SOPS_AGE_KEY_FILE=$age_key" \
  "$sops_bin" exec-env "$secrets_file" "$command_string"
