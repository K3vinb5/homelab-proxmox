---
name: repo-dependency-management
description: >-
  Add, pin, verify, and document dependencies for the homelab-proxmox repository.
  Use this whenever a new CLI tool, Debian package, ArtCraft/MailCraft app, OpenCode
  skill, secret input, or other external artifact needs to become part of the
  rebuildable agent-dev setup. Explains where each dependency type belongs, how to
  pin version/URL/SHA256, how to wire install and verification tasks, and how to
  keep the repository clean and reproducible.
---

# Repository dependency management

This repository treats dependency installation as reviewed, version-controlled
configuration. A dependency is not "added" until its source, pin, install path,
verification, and documentation are all in Git.

## Decide the dependency type first

| Dependency | Where it belongs | Install mechanism |
|---|---|---|
| Debian system package | `ansible/vars/main.yml` or `ansible/vars/tooling-cli.yml` | `apt` from the pinned snapshot |
| Standalone CLI release | `ansible/vars/tooling-cli.yml` | verified archive/binary under `/opt/<name>-<version>` + `/usr/local/bin` symlink |
| ArtCraft/MailCraft desktop app | `ansible/vars/craft.yml` | verified `.deb` under `/opt/artcraft/<name>/` + `dpkg -i` |
| OpenCode skill | `ansible/files/skills/<name>/` | exact-set copy to `/etc/opencode/skills/<name>/` |
| Guest auth/secret | `secrets/secrets.json` | SOPS ciphertext restored by Ansible with `no_log` |
| Documentation/design | `docs/`, `SPEC.md`, `STATUS.md` | updated in the same change |

Do not add controller bootstrap scripts, committed binaries, floating `latest`
downloads, or a second ownership path for an artifact already managed elsewhere.

## Pinning rules

1. Use an exact version, full download URL, and SHA256.
2. Prefer the upstream release API digest or official checksum manifest, then verify
   the downloaded bytes before installation.
3. Never resolve `latest` during deployment. Upgrades are a repo edit plus a rerun.
4. Keep the versioned install path (`/opt/<name>-<version>`) and explicit symlink.
5. Preserve already-installed exact versions; refuse mismatches instead of downgrading
   or silently replacing.

## Implementation checklist

1. Add the pin to the correct vars file.
2. Add idempotent install tasks to the matching task file.
3. Add read-only verification tasks: version, checksum/path/link, and a smoke command.
4. Wire the task file into `agent-dev.yml` and `verify.yml` if it is a new slice.
5. Update `docs/agent-dev-tooling-design.md`, `SPEC.md`, and `STATUS.md`.
6. Run `git diff --check`, bash/YAML/syntax checks, and the relevant lint/fixture tests.
7. Keep secrets out of Git and logs. Use SOPS ciphertext and `no_log` for credential
   restoration.
8. Open a PR with the exact pins and test results; do not claim runtime deployment
   unless the guest has actually converged and passed the checks.

## Common mistakes

- Adding a binary to the repo instead of downloading a pinned upstream artifact.
- Forgetting the verification task, so a broken install is invisible.
- Installing a package manually on the guest and never codifying it.
- Committing plaintext tokens or private keys.
- Updating a URL without updating its checksum and expected installed version.
