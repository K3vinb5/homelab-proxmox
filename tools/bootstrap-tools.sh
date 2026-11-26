#!/usr/bin/env bash
# Idempotent controller bootstrap: locked Python tooling, pinned SOPS, pinned
# Ansible collection, and the NoCloud seed ISO. Everything lands under .tools/
# or build/, both Git-ignored. Never uses sudo, a system package manager, or a
# curl-to-shell pipe.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tools_dir=$repo_root/.tools
bin_dir=$tools_dir/bin
cache_dir=$tools_dir/uv-cache
venv_dir=$tools_dir/venv-ansible
collections_dir=$tools_dir/ansible/collections

sops_version=3.13.3
sops_sha256=e5bec3346a873ae91d871550f3e698c1aad962aff462a080e40f25fde17fef6b
sops_url=https://github.com/getsops/sops/releases/download/v${sops_version}/sops-v${sops_version}.linux.amd64
sops_bin=$bin_dir/sops

mkdir -p "$bin_dir" "$cache_dir" "$collections_dir" "$tools_dir/downloads"

echo "== sops v$sops_version"
if [ -x "$sops_bin" ] && printf '%s  %s\n' "$sops_sha256" "$sops_bin" | sha256sum -c - >/dev/null 2>&1; then
  echo "already installed: $sops_bin"
else
  tmp=$(mktemp "$bin_dir/.sops.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL --retry 3 --max-time 180 -o "$tmp" "$sops_url"
  printf '%s  %s\n' "$sops_sha256" "$tmp" | sha256sum -c -
  chmod 0755 "$tmp"
  mv -f "$tmp" "$sops_bin"
  trap - EXIT
  echo "installed: $sops_bin"
fi
"$sops_bin" --version

echo "== uv sync (locked)"
export UV_CACHE_DIR=$cache_dir
export UV_PROJECT_ENVIRONMENT=$venv_dir
cd "$repo_root"
uv sync --project ansible --locked

echo "== ansible collection"
"$venv_dir/bin/ansible-galaxy" collection install \
  -r ansible/requirements.yml \
  -p "$collections_dir"
ANSIBLE_COLLECTIONS_PATH=$collections_dir \
  "$venv_dir/bin/ansible-galaxy" collection list community.sops

echo "== cloud-init seed"
"$venv_dir/bin/python" tools/make-cloud-init-seed.py

echo "== bootstrap complete"
echo "venv        : $venv_dir"
echo "collections : $collections_dir"
echo "sops        : $sops_bin"
