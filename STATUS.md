# STATUS

Last executed: 2026-11-26 (evidence 20–21). Branch `ansible-agent-dev`.
Machine: desktop → Proxmox VE 9.2.41 `pve` at `https://192.168.1.210:8006/`.

Current target: one Debian 13 `agent-dev` guest managed by Terraform for infrastructure,
an API-only NoCloud seed for first boot, and Ansible for packages, files and services.
OpenCode `2.4.1` and T3 `0.1.12` are required default tools; XFCE on X11 is the mandatory
graphical sandbox; SOPS + age is the single secret source.

**No valid runtime deployment exists.** The design is implemented and statically checked;
no apply, boot, Ansible run or service start has happened for it. The acceptance checklist
in `README.md` is entirely open.

## 2026-11-26 — Static implementation checks pass (evidence 20)

Twenty checks passed, with no Proxmox change and no secret value printed:

- Branch `ansible-agent-dev`; `git diff HEAD --check` clean.
- Tool pins read from `ansible/uv.lock`: `ansible-core` `2.21.6`, `ansible-lint`
  `26.11.1`, `yamllint` `1.38.0`, `pycdlib` `1.22.0`, `shellcheck-py` `0.11.0.1`;
  `community.sops` `2.5.1`; local `sops 3.13.3`.
- `sops filestatus secrets/secrets.json` → `{"encrypted":true}`; all four expected keys
  present and non-empty (names only).
- SSH key relocation: `secrets/private/agent-dev_ed25519` is mode 0600 and its derived
  public key matches `inventory/agent-dev.pub`; the old home-directory private key was
  removed; no private key is tracked. `secrets/private/legacy/` was removed after
  verification.
- Snapshot archive: `trixie`, `trixie-updates` and `trixie-security` Release files at
  timestamp `20261124T000000Z` returned HTTP 200.
- Artifact hashes and archive layouts match the pins for OpenCode `2.4.1` and T3 `0.1.12`.
- Seed ISO built and reopened for verification: volume ID `CIDATA`, Joliet/Rock Ridge
  names and file contents verified, SHA256 sidecar OK.
- Inventory parses as JSON with the intended VMID, name, MAC and network facts.
- All three playbooks pass `--syntax-check`; Ansible lint and yamllint pass; the shell
  scripts pass `bash -n` and `shellcheck`; the seed builder compiles.

These are static checks only. They do not prove a boot, a service, a GUI or idempotency.

## 2026-11-26 — Terraform plan, never applied (evidence 21)

With the current local state, `terraform plan -detailed-exitcode` exited 2 with exactly:

```text
Plan: 1 to add, 1 to change, 0 to destroy.
```

- Add: `proxmox_virtual_environment_file.agent_dev_seed` (SHA256
  `bc3e7c05fdb39f4c4e6ed7dac59f896afef708a9c4f111349a376493255424ed`).
- In-place change: `proxmox_virtual_environment_vm.agent_dev` — attach the seed as `ide3`,
  remove the legacy `initialization` block, and disable provider `wait_for_ip`. No disk
  change.
- No destroy, no replacement, no secret value in the plan.

The plan is not an apply. No Proxmox resource was created or changed.

## Verification status

| Item | Implemented | Verified |
| --- | --- | --- |
| Terraform image/seed/VM/guards | Yes | Static checks and plan 21; never applied |
| NoCloud seed (pycdlib, CIDATA) | Yes | Built, reopened, names/contents and SHA256 verified |
| Ansible Debian snapshot, XFCE, LightDM, OpenCode, T3 | Yes | Syntax/lint only; never run on a guest |
| Unified deploy and readiness scripts | Yes | `bash -n`/syntax only |
| Secrets layout, controller lookup, key handling | Yes | `sops filestatus`, key presence, public-key match |
| cloud-init schema/status on a booted guest | Code present | Not observed |
| qemu-guest-agent active | Code present | Not observed |
| Ansible first run and second `changed=0` | Code present | Not observed |
| XFCE session, input effect, non-blank screenshot | Code present | Not observed |
| T3 loopback listener and policy | Code present | Not observed |
| OpenCode provider-authenticated request | Code present | Not observed |
| Zero failed services | Code present | Not observed |
| Destroy/rebuild drill | Procedure documented | Not performed |

## History — NixOS route abandoned before deployment (evidence 12–19)

Earlier work built a NixOS image route on `nixos-agent-dev-wip`. It was abandoned before
any deployment: builds failed at store-path import and raw-read checks
(`icu4c-78.3`, `nixos-26.11.20261122.619c39f`, `hwdb.bin` and the quarantined image), with
a single targeted repair and retry also failing on a new path. No NixOS image was
published and no NixOS runtime was delivered. That route and its build-route blocker are
not part of the current Ansible design.

## Guards and state

- Proxmox deletion protection defaults to true; Terraform keeps
  `prevent_destroy = true`.
- `tools/deploy-agent-dev.sh` refuses any plan containing deletes or replacements and
  never passes `-replace`; destructive replacement is a separate reviewed workflow.
- State: `terraform/terraform.tfstate` plus backup, mode 0600, Git-ignored. Local backend,
  no locking; concurrent applies are unsafe.
- `secrets/private/` is Git-ignored and is the only copy of the age identity and active
  SSH private key. The user backs it up separately.

## Open follow-ups

- Run the real deploy and complete every acceptance check, including the explicit
  destroy/rebuild drill.
- Prove Ansible idempotency (`changed=0` on a second run).
- Prove the XFCE session, observed input and non-blank screenshot.
- Prove T3's loopback listener/policy and a minimal OpenCode provider-authenticated
  request; confirm zero failed services.
- Confirm the Huawei reservation for `192.168.1.211` / `02:ad:de:00:00:64`.
- Remote Terraform backend and locking remain deferred.
- Hardening remains deferred: `PROXMOX_VE_INSECURE=true`, broad token role, provider
  version floors, CI and scanners.
- No valid runtime deployment exists yet, so this project is not rebuildable from scratch
  in practice.

## Evidence

`/tmp/opencode/homelab-proxmox-evidence/` (mode 700):

- `20-ansible-implementation.log` — static checks: pins, SOPS state, key relocation and
  public-key match, snapshot availability, artifact hashes, seed ISO verification,
  inventory, playbook syntax, lint and Terraform checks.
- `21-terraform-ansible-plan.log`, `21-terraform-ansible-plan.txt` — plan and sanitized
  plan text: 1 add, 1 in-place change, 0 destroy; no disk change or secret value.
