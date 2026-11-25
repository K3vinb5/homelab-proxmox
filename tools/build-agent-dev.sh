#!/usr/bin/env bash
# Build the pinned first-boot qcow2 image for agent-dev with integrity gates.
#
# Outputs (all git-ignored):
#   build/agent-dev-image         GC root pointing at the built image directory
#   build/agent-dev.qcow2         convenience symlink to the single inner qcow2
#   build/agent-dev.qcow2.sha256  recorded checksum + provenance
#
# Gates, in order, each a hard failure:
#   1. exclusive flock so two invocations cannot build the same derivation concurrently
#   2. exactly one qcow2 in the output directory (the inner name carries the NixOS label,
#      so it is discovered, never hardcoded)
#   3. Nix's registered narHash for the output directory == the narHash computed from the
#      bytes on disk (catches an overwritten or drifting store path)
#   4. qemu-img info + check, read-only, with the NAR hash re-verified afterwards
#   5. the qcow2 is hashed twice and both reads must agree
#   6. only then are the symlink and the sidecar published, both naming the same store path
#
# Never runs qemu-img repair and never writes to a store file.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
nix_bin=${NIX_BIN:-/home/kevin/.local/share/homelab-proxmox/nix-portable/bin/nix}
nix_portable=${NIX_PORTABLE:-/home/kevin/.local/share/homelab-proxmox/nix-portable/nix-portable}
image_attr=".#nixosConfigurations.agent-dev-image.config.system.build.images.qemu-efi"

build_dir="$repo_root/build"
out_link="$build_dir/agent-dev-image"
image_link="$build_dir/agent-dev.qcow2"
sha_file="$build_dir/agent-dev.qcow2.sha256"
lock_file="$build_dir/.build.lock"

# The disk-image build shares its TMPDIR with the installer VM, and Nix inside that VM
# requires every path component of TMPDIR to be world-searchable. When that does not hold
# for the toolchain wrapper's default TMPDIR, set NIX_TMPDIR to a directory on the root
# filesystem whose parents are mode 0755 (for example /var/tmp/homelab-proxmox-nix-tmp)
# and this script calls nix-portable directly with it.
nix_run() {
  if [ -n "${NIX_TMPDIR:-}" ]; then
    NP_LOCATION=${NP_LOCATION:-/home/kevin/.local/share/homelab-proxmox/nix-portable} \
      XDG_CACHE_HOME=${XDG_CACHE_HOME:-$HOME/.cache/homelab-proxmox} \
      NP_RUNTIME=${NP_RUNTIME:-bwrap} \
      TMPDIR=$NIX_TMPDIR \
      "$nix_portable" "$@"
  else
    "$nix_bin" "$@"
  fi
}

# Nix prints logical /nix/store/... paths, but the unprivileged toolchain keeps its store
# under NP_LOCATION, so a logical path is not reachable literally from this shell.
np_store_root=${NP_STORE_ROOT:-${NP_LOCATION:-/home/kevin/.local/share/homelab-proxmox/nix-portable}/.nix-portable/nix/store}

resolve_path() {
  local logical=$1
  case "$logical" in
    /nix/store/*)
      if [ -e "$np_store_root/${logical#/nix/store/}" ]; then
        printf '%s\n' "$np_store_root/${logical#/nix/store/}"
        return 0
      fi
      ;;
  esac
  if [ -e "$logical" ]; then
    printf '%s\n' "$logical"
    return 0
  fi
  return 1
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

# nar_hash <logical store path>: NAR hash of the path as Nix serialises it.
nar_hash() {
  local logical=$1 out
  out=$(nix_run nix hash path "$logical" 2>/dev/null | tail -1) || true
  if [ -z "$out" ]; then
    # Fall back to hashing the physical directory when the logical path is not visible.
    local physical
    physical=$(resolve_path "$logical") || return 1
    out=$(nix_run nix hash path "$physical" 2>/dev/null | tail -1) || true
  fi
  [ -n "$out" ] || return 1
  printf '%s\n' "$out"
}

# registered_nar_hash <logical store path>: what the Nix database says the bytes are.
registered_nar_hash() {
  local logical=$1 out
  out=$(nix_run nix path-info --json "$logical" 2>/dev/null | jq -r 'to_entries[0].value.narHash // empty' 2>/dev/null) || true
  [ -n "$out" ] && [ "$out" != "null" ] || return 1
  printf '%s\n' "$out"
}

verify_nar() {
  local logical=$1 label=$2 registered computed
  registered=$(registered_nar_hash "$logical") || die "$label: no registered narHash for $logical"
  computed=$(nar_hash "$logical") || die "$label: could not compute the narHash of $logical"
  if [ "$registered" != "$computed" ]; then
    die "$label: NAR hash mismatch for $logical
       registered: $registered
       computed:   $computed
       The bytes on disk are not what Nix registered. Do not upload, repair or boot this path."
  fi
  printf '%s: narHash registered == computed (%s)\n' "$label" "$registered"
  printf '%s\n' "$registered"
}

cd "$repo_root"
mkdir -p "$build_dir"

# 1. Serialise invocations. The lock is held until the script exits.
exec 9>"$lock_file"
if ! flock -n 9; then
  die "another build of this image is running (lock: $lock_file)"
fi

# Clear stale publications before building, so a failed build can never leave a symlink or
# sidecar that describes an older artifact.
rm -f "$image_link" "$sha_file"

# Clear the stale GC root before building, so a failed build cannot leave a root behind.
if [ -L "$out_link" ]; then
  rm -f "$out_link"
elif [ -d "$out_link" ]; then
  die "$out_link exists and is not a symlink; refusing to delete a directory"
fi

echo "== nix build $image_attr"
nix_opts=(--extra-experimental-features 'nix-command flakes')
if [ ! -e /dev/kvm ]; then
  # The NixOS disk-image derivation declares the `kvm` system feature because it runs the
  # installer inside QEMU. QEMU is invoked with `-machine accel=kvm:tcg`, so without
  # /dev/kvm it falls back to software emulation: slower, same qcow2 output.
  echo "note: /dev/kvm absent; building the disk image under QEMU TCG" >&2
  nix_opts+=(--option system-features "kvm benchmark big-parallel nixos-test uid-range")
fi

nix_run nix build "${nix_opts[@]}" --out-link "$out_link" "$image_attr"

# The GC root now exists; everything below either publishes a verified artifact or fails.
logical_out=$(readlink "$out_link")
case "$logical_out" in
  /nix/store/*) ;;
  *) die "unexpected out-link target: $logical_out" ;;
esac
physical_out=$(resolve_path "$logical_out") || die "cannot resolve $logical_out in $np_store_root"
echo "store path: $logical_out"
echo "image dir : $physical_out"

# 2. Exactly one qcow2.
mapfile -t images < <(find -L "$physical_out" -maxdepth 1 -type f -name '*.qcow2' | sort)
if [ "${#images[@]}" -ne 1 ]; then
  printf 'error: expected exactly one qcow2 in %s, found %s\n' "$physical_out" "${#images[@]}" >&2
  printf '  %s\n' "${images[@]:-<none>}" >&2
  exit 1
fi
image=${images[0]}
image_name=$(basename "$image")
printf 'qcow2: %s\n' "$image_name"

# 3. Registered vs computed NAR hash, before anything reads the image.
nar_before=$(verify_nar "$logical_out" "pre-qemu-img")

# File mode of a Nix store output; qemu-img must not need write access.
file_mode=$(stat -L -c %a "$image")

# 4. qemu-img info + check, read-only. No repair flag is ever passed.
echo "== qemu-img info"
qemu-img info "$image"
echo "== qemu-img check (read-only)"
qemu-img check "$image"

nar_after=$(verify_nar "$logical_out" "post-qemu-img")
if [ "$nar_before" != "$nar_after" ]; then
  die "narHash changed across qemu-img: $nar_before -> $nar_after"
fi

# 5. Two independent reads of the qcow2 must agree.
echo "== sha256 (read 1)"
sha_first=$(sha256sum "$image" | awk '{print $1}')
echo "$sha_first"
echo "== sha256 (read 2)"
sha_second=$(sha256sum "$image" | awk '{print $1}')
echo "$sha_second"
[ "$sha_first" = "$sha_second" ] || die "two reads of $image disagree: $sha_first vs $sha_second"
echo "sha256 stable across two reads: $sha_first"

# 6. Publish. Sidecar and symlink are written to temporary names and renamed, sidecar last,
# so a reader either sees the previous complete pair or this one, never a mixed pair.
built_utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
tmp_sha="$sha_file.tmp.$$"
tmp_link="$image_link.tmp.$$"
trap 'rm -f "$tmp_sha" "$tmp_link"' EXIT

{
  printf '%s  %s\n' "$sha_first" "$image"
  printf '# nix_store_path: %s\n' "$logical_out"
  printf '# image: %s\n' "$image_name"
  printf '# nar_hash: %s\n' "$nar_before"
  printf '# file_mode: %s\n' "$file_mode"
  printf '# built_utc: %s\n' "$built_utc"
  printf '# image_attr: %s\n' "$image_attr"
} >"$tmp_sha"

ln -sfn "$image" "$tmp_link"
mv -fT "$tmp_link" "$image_link"
mv -f "$tmp_sha" "$sha_file"
trap - EXIT

# Read back what was published and prove both name the same artifact.
sidecar_sha=$(awk 'NR==1{print $1}' "$sha_file")
sidecar_path=$(awk 'NR==1{print $2}' "$sha_file")
link_target=$(readlink "$image_link")
[ "$sidecar_sha" = "$sha_first" ] || die "sidecar hash $sidecar_sha != verified $sha_first"
[ "$sidecar_path" = "$link_target" ] || die "sidecar path $sidecar_path != symlink target $link_target"
[ "$(sha256sum "$(readlink -f "$image_link")" | awk '{print $1}')" = "$sidecar_sha" ] ||
  die "artifact hash no longer matches the sidecar"

echo "== published"
echo "store path : $logical_out"
echo "artifact   : $image_link -> $link_target"
echo "sha256     : $sidecar_sha"
echo "narHash    : $nar_before"
echo "sidecar    : $sha_file"
