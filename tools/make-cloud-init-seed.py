#!/usr/bin/env python3
"""Build the NoCloud seed ISO for agent-dev from the committed cloud-init files.

The seed is API-only: Terraform uploads this ISO and attaches it as the VM's
``ide3`` CD-ROM. Terraform must NOT define a ``initialization``/``cloudinit``
block, because that would generate a second, competing seed.

Requirements honoured here:

* the single SSH public key is read from ``inventory/agent-dev.pub`` at
  generation time -- no second copy of the key exists in the repo;
* ``user-data`` contains the placeholder ``__SSH_PUBLIC_KEY__`` which is
  substituted with that key;
* the ISO volume identifier is ``CIDATA``;
* Joliet and Rock Ridge names are the plain lowercase file names;
* the written ISO is reopened with pycdlib and its volume id, names and
  contents are verified without a privileged mount;
* a ``.sha256`` sidecar is published next to the ISO.

Run through the locked controller environment (dependencies must already be synced):

    uv run --project ansible --locked --no-sync python tools/make-cloud-init-seed.py
"""

from __future__ import annotations

import argparse
import hashlib
import io
import os
import sys
from pathlib import Path

import pycdlib

PLACEHOLDER = "__SSH_PUBLIC_KEY__"
SEED_FILES = ("user-data", "meta-data", "network-config")
VOLUME_ID = "CIDATA"


def fail(message: str) -> "NoReturn":  # noqa: F821 - string annotation avoids an import
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def read_public_key(path: Path) -> str:
    try:
        key = path.read_text(encoding="utf-8").strip()
    except OSError as exc:
        fail(f"cannot read public key {path}: {exc}")
    parts = key.split()
    if len(parts) < 2 or parts[0] != "ssh-ed25519":
        fail(f"{path} does not contain a single ssh-ed25519 public key")
    return key


def render_files(cloud_init_dir: Path, public_key: str) -> dict[str, bytes]:
    rendered: dict[str, bytes] = {}
    for name in SEED_FILES:
        source = cloud_init_dir / name
        try:
            text = source.read_text(encoding="utf-8")
        except OSError as exc:
            fail(f"cannot read {source}: {exc}")
        if name == "user-data":
            count = text.count(PLACEHOLDER)
            if count != 1:
                fail(f"{source} must contain {PLACEHOLDER} exactly once, found {count}")
            text = text.replace(PLACEHOLDER, public_key)
            if not text.startswith("#cloud-config"):
                fail(f"{source} must start with '#cloud-config'")
        if PLACEHOLDER in text:
            fail(f"{source} still contains {PLACEHOLDER} after rendering")
        rendered[name] = text.encode("utf-8")
    return rendered


def build_iso(files: dict[str, bytes], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    tmp = output.with_name(output.name + ".tmp")
    iso = pycdlib.PyCdlib()
    try:
        iso.new(interchange_level=3, joliet=3, rock_ridge="1.09", vol_ident=VOLUME_ID)
        for name in SEED_FILES:
            data = files[name]
            # ISO 9660 identifier plus matching Joliet and Rock Ridge names.
            iso.add_fp(
                io.BytesIO(data),
                len(data),
                f"/{name.upper().replace('-', '_')}.;1",
                rr_name=name,
                joliet_path=f"/{name}",
            )
        iso.write(str(tmp))
    finally:
        iso.close()
    os.replace(tmp, output)
    output.chmod(0o644)


def verify_iso(files: dict[str, bytes], output: Path) -> None:
    iso = pycdlib.PyCdlib()
    try:
        iso.open(str(output))
        volume_id = iso.pvd.volume_identifier.decode("utf-8", "replace").strip("\x00 ")
        if volume_id != VOLUME_ID:
            fail(f"volume id is {volume_id!r}, expected {VOLUME_ID!r}")

        rock_ridge_names = set()
        joliet_names = set()
        for child in iso.list_children(iso_path="/"):
            if child.is_dir():
                continue
            rr = child.rock_ridge.name() if child.rock_ridge is not None else None
            if rr is not None:
                rock_ridge_names.add(rr.decode("utf-8"))
        for child in iso.list_children(joliet_path="/"):
            if child.is_dir():
                continue
            # Joliet directory records store names as UCS-2 big-endian.
            joliet_names.add(child.file_identifier().decode("utf-16-be"))

        expected = set(SEED_FILES)
        if rock_ridge_names != expected:
            fail(f"Rock Ridge names are {sorted(rock_ridge_names)}, expected {sorted(expected)}")
        if joliet_names != expected:
            fail(f"Joliet names are {sorted(joliet_names)}, expected {sorted(expected)}")

        for name in SEED_FILES:
            buf = io.BytesIO()
            iso.get_file_from_iso_fp(buf, joliet_path=f"/{name}")
            if buf.getvalue() != files[name]:
                fail(f"verified content of {name} does not match the rendered source")
    finally:
        iso.close()


def input_digest(paths: list[Path]) -> str:
    digest = hashlib.sha256()
    for path in paths:
        data = path.read_bytes()
        digest.update(str(path).encode("utf-8"))
        digest.update(b"\0")
        digest.update(str(len(data)).encode("ascii"))
        digest.update(b"\0")
        digest.update(data)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--cloud-init-dir",
        type=Path,
        default=None,
        help="directory containing user-data, meta-data, network-config",
    )
    parser.add_argument(
        "--public-key",
        type=Path,
        default=None,
        help="SSH public key substituted for the placeholder (default inventory/agent-dev.pub)",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=None,
        help="output ISO path (default build/agent-dev-seed.iso)",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="regenerate even when the recorded inputs are unchanged",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    cloud_init_dir = (args.cloud_init_dir or repo_root / "cloud-init").resolve()
    public_key_path = (args.public_key or repo_root / "inventory" / "agent-dev.pub").resolve()
    output = (args.output or repo_root / "build" / "agent-dev-seed.iso").resolve()

    sidecar = output.with_name(output.name + ".sha256")
    manifest = output.with_name(output.name + ".inputs.sha256")
    public_key = read_public_key(public_key_path)
    digest_inputs = input_digest(        [
            cloud_init_dir / "user-data",
            cloud_init_dir / "meta-data",
            cloud_init_dir / "network-config",
            public_key_path,
            Path(__file__).resolve(),
        ]
    )

    if (
        not args.force
        and output.is_file()
        and sidecar.is_file()
        and manifest.is_file()
        and manifest.read_text(encoding="utf-8").strip() == digest_inputs
        and sidecar.read_text(encoding="utf-8").split()[0] == hashlib.sha256(output.read_bytes()).hexdigest()
    ):
        print(f"seed iso unchanged: {output}")
        print(f"sha256   : {hashlib.sha256(output.read_bytes()).hexdigest()}")
        return 0

    files = render_files(cloud_init_dir, public_key)
    build_iso(files, output)
    verify_iso(files, output)

    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    sidecar.write_text(f"{digest}  {output}\n", encoding="utf-8")
    sidecar.chmod(0o644)
    manifest.write_text(digest_inputs + "\n", encoding="utf-8")
    manifest.chmod(0o644)

    print(f"seed iso : {output}")
    print(f"sha256   : {digest}")
    print(f"sidecar  : {sidecar}")
    print(f"key file : {public_key_path}")
    print("verified : volume id, Joliet/Rock Ridge names, file contents")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
