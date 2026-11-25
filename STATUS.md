# STATUS

Last executed: 2026-11-25. Machine: desktop → Proxmox VE 9.2.41 `pve` at
`https://192.168.1.210:8006/`.

Current guest is a **transitional Debian 13** VM. The intended target (NixOS guest
configured from Git, T3 Code server + OpenCode V2 by default, SOPS-based secrets) is
**not implemented**; this file records only what was actually executed and verified.
Terraform files now live in `terraform/` and every command runs from the repository
root as `terraform -chdir=terraform ...`.

## Applied changes — guest bootstrap (executed before the relocation)

These commands ran from the repository root on 2026-11-25, when `main.tf` and
`terraform.tfstate` were still at the root. Paths and `-chdir` have since changed;
the results are historical fact, not a current command recipe.

| Phase | Command (as executed) | Result |
| --- | --- | --- |
| 1 | `terraform apply /tmp/opencode/agent-dev-phase1.tfplan` | `2 added, 0 changed, 0 destroyed` (image + VM) |
| 2 | `terraform apply /tmp/opencode/agent-dev-phase2.tfplan` | `0 added, 1 changed, 0 destroyed` (`agent.wait_for_ip` only) |
| check | `terraform plan -detailed-exitcode` after phase 2 | exit 0, no changes |

No destroy, no replacement, no hardware change, no host change.

## 2026-11-25 — Terraform directory relocation (no infrastructure change)

Mechanical move only: `git mv` of `main.tf`, `variables.tf`, `outputs.tf`,
`providers.tf`, `versions.tf`, `.terraform.lock.hcl` into `terraform/`, plus
`mv` of `terraform.tfstate`, `terraform.tfstate.backup`, and `.terraform/` into the
same directory preserving modes (state 0600). No HCL content was edited in this
step, no resource was created, changed, or destroyed, and no apply or destroy was
run.

| Command (from repository root) | Exit | Result |
| --- | --- | --- |
| pre-move state backup to `08-pre-reorg-terraform.tfstate` (0600) | 0 | sha256 `66e7733f831b6614c2b980c0938daf347b4ea99a7f30700d7ab1bc263aa17988`, matches moved `terraform/terraform.tfstate` |
| `terraform -chdir=terraform fmt -check -diff` | 0 | no diff |
| `terraform -chdir=terraform init -input=false -lockfile=readonly` | 0 | reused `bpg/proxmox` 0.123.1 from the lock file, no version change |
| `terraform -chdir=terraform validate` | 0 | `Success! The configuration is valid.` |
| `terraform -chdir=terraform plan -detailed-exitcode -input=false -out=/tmp/opencode/agent-dev-reorg.tfplan` | 0 | `No changes. Your infrastructure matches the configuration.` |
| `git diff --check` | 0 | no whitespace errors |
| `git diff --cached -M --numstat` | 0 | all six files are 100% renames, `0 0` lines changed |

Notes on the plan check:

- A **no-change plan is not an apply**. Exit 0 means the moved configuration
  matches the live state; nothing was written to Proxmox.
- `-lockfile=readonly` is an `init`-only flag. The brief's plan command included it;
  Terraform 1.17.2 rejected it (`flag provided but not defined: -lockfile`, exit 1)
  before contacting the API. The plan was then run without it, and
  `sha256sum terraform/.terraform.lock.hcl` was identical before and after
  (`c050c1a59dfc1547d03f7b2849ff37d56131caf5fb00692cc3fa7e7a83071c46`), proving the
  lock file was untouched.
- State was verified against the pre-move backup by sha256 **before** any Terraform
  command ran, and no empty state was ever created.

## 2026-11-25 — Provisioning and secrets research concluded (design only)

No infrastructure, HCL, state, API, guest or apply change. The research result is
written to `docs/nixos-agent-dev-design.md` and linked from `SPEC.md` and
`README.md`:

- **Image**: self-built, pinned NixOS EFI qcow2 → `proxmox_virtual_environment_file`
  local upload with checksum → `disk.import_from`. Target removes the Debian
  download and `initialization {}`; NixOS owns users, SSH, MAC-matched static
  networking, packages, services and `qemu-guest-agent` from first boot.
  `nixos-anywhere` + Disko rejected for this VM.
- **Tools**: OpenCode V2 and T3 Code (headless `t3 serve`; T3's OpenCode driver owns
  provider credentials). Availability in the chosen nixpkgs revision is unverified.
- **Secrets**: SOPS + age selected (`git-crypt` rejected). Per-context age
  identities, public recipients in `.sops.yaml`, private keys outside Git with an
  operator recovery copy. Delivery: `sops exec-env` (Terraform), `sops-nix`
  (`/run/secrets`), root-only runtime files (containers), GitOps SOPS decryption only
  if Kubernetes is later selected.
- **Key bootstrap**: scripted SSH-stdin delivery to a fresh guest, then code-driven
  `nixos-rebuild`/service activation. Initial values and the operator recovery key
  stay external, human-held.

Still unverified, and not to be described as working: first boot on this PVE/OVMF,
`import_from`-change replacement semantics, package presence/versions, exact
T3/OpenCode units/ports/exposure/client auth, end-to-end scripted key delivery,
OAuth-versus-API-key readiness, and any zero-touch rebuild.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors |

## Decisions recorded (2026-11-25)

Recorded in `SPEC.md`; none of the target items below is implemented:

- Only `agent-dev` targets NixOS; other VM distro choices are deferred.
- Terraform owns Proxmox resources; the NixOS configuration owns the guest OS,
  packages, files, users, and enabled services.
- The Debian VM and its two-phase bootstrap are transitional/historical. Debian is
  not preserved or used for the target; `agent-dev` is disposable for
  testing/replacement/deletion.
- Both deletion guards stay until a separately inspected replacement plan; this
  change performed no apply/destroy.
- T3 Code server and OpenCode V2 are required default tools in the target guest,
  with non-secret provider configuration in Git. The selected deployment — headless
  `t3 serve`, with T3's OpenCode driver so OpenCode owns provider credentials — is in
  `docs/nixos-agent-dev-design.md` §2; exact units, ports and exposure remain
  unspecified.
- SOPS + age is the **selected** common encrypted-Git secrets source (not
  `git-crypt`), scoped beyond the guest to Terraform provider credentials and future
  container/Kubernetes VMs. Per-platform delivery and the scripted age-key bootstrap
  are specified in `docs/nixos-agent-dev-design.md` §4–§5 and are not implemented.
- Local Terraform backend/state remains; remote backend and locking are deferred.
  No hardening pass: `required_version`, `ignore_changes`, provider
  privileges/TLS, CI, and scanners are unchanged.

## Live VM (verified via API and inside the guest)

Transitional Debian guest; the target guest configuration does not exist yet.

- VMID 100, `agent-dev`, `status=running`, `qmpstatus=running`, `onboot=1`, `protection=1`.
- 8 vCPU (`cores=8`, `sockets=1`, CPU type `x86-64-v2-AES`), `memory=12288` MiB.
- Disk `scsi0` `local-lvm:vm-100-disk-1`, `size=200G`, `discard=on`, `iothread=1`; guest root ext4 196.7 G.
- `bios=ovmf`, `machine=q35`, `scsihw=virtio-scsi-single`, `efidisk0` 4M with pre-enrolled keys off.
- NIC `net0` `virtio=02:ad:de:00:00:64,bridge=vmbr0`.
- Guest: Debian GNU/Linux 13.8 (trixie), hostname `agent-dev`, `nproc=8`,
  `MemTotal=12185228 kB`, IP `192.168.1.211/24` on `eth0`, default route via
  `192.168.1.1`, DNS `1.1.1.1`, `sudo=ok`, HTTPS to deb.debian.org `200`.
- `cloud-init status`: `done` (degraded only by upstream `user`/`users`
  deprecation warnings, no errors).
- `/etc/netplan/50-cloud-init.yaml` (0600 root) matches MAC `02:ad:de:00:00:64`,
  address `192.168.1.211/24`, route `default via 192.168.1.1`, DNS `1.1.1.1`.

## Guest agent

- `qemu-guest-agent` `1:10.0.13+ds-0+deb13u1` installed over ordinary SSH as
  `agent@192.168.1.211` with `~/.ssh/homelab_agent_dev_ed25519`.
- `systemctl is-active qemu-guest-agent` → `active`; `is-enabled` → `static`
  (Debian ships the unit static; this is expected, not a failure).
- Proxmox `GET /nodes/pve/qemu/100/agent/network-get-interfaces` returns `eth0`
  with MAC `02:ad:de:00:00:64` and `192.168.1.211/24`.
- Terraform state holds `ipv4_addresses = [["127.0.0.1"], ["192.168.1.211"]]`,
  `network_interface_names = ["lo", "eth0"]`, `mac_addresses` includes
  `02:AD:DE:00:00:64`. `wait_for_ip { ipv4 = true, cidrs = ["192.168.1.0/24"] }`.
- This manual install is historical: on NixOS the QEMU guest agent must be declared
  in the guest configuration instead.

## Guards

- Proxmox deletion protection `protection=1`; Terraform `prevent_destroy = true`.
- `terraform -chdir=terraform plan -destroy` is a non-executing guard test and must
  fail with `prevent_destroy` (see evidence 06, executed before the relocation).
- State: `terraform/terraform.tfstate` + `.backup`, mode 0600, both Git-ignored. No
  state or secrets are in Git.
- Git: `origin` is the private `K3vinb5/homelab-proxmox` repository on Gitea;
  `main` tracks `origin/main`.

## Evidence

`/tmp/opencode/homelab-proxmox-evidence/` (mode 700):

- `01-phase1-plan-apply.log`, `01-phase1-plan.txt`, `01-phase1-apply.out`,
  `01-phase1-post-apply-api.log`
- `02-guest-wait-ssh.log`, `02-guest-network-cloudinit-resources.log`,
  `02-guest-netplan.log`
- `03-qga-bootstrap.log`, `03-qga-api-visibility.log`
- `04-phase2-plan.txt`, `04-phase2-apply.out`, `04-phase2-refresh.log`
- `05-api-verification.log`, `05-final-checks.log`
- `06-destroy-guard.log` (`plan -destroy` exit 1, `lifecycle.prevent_destroy`)
- `07-agent-config-inventory.log` (read-only guest OS, package, network, timer,
  and service inventory; SSH exit 0, no guest changes)
- `08-terraform-reorg.log` (mode 0600; relocation commands, state metadata and
  sha256, `fmt`/`init`/`validate`/`plan` output and exit codes, the rejected
  `-lockfile` plan attempt, and the lock-file checksum before/after)
- `08-pre-reorg-terraform.tfstate` (mode 0600; pre-move state copy, sha256
  `66e7733f831b6614c2b980c0938daf347b4ea99a7f30700d7ab1bc263aa17988`)

Note: the first SSH readiness loop failed on a zsh quoting mistake in the retry
helper (the whole option string was passed as one `-i` argument). No
configuration changed; the loop was rerun with explicit `ssh -i ... -o ...`
arguments and connected on the first attempt of the retry
(`02-guest-wait-ssh.log`).

## Unresolved / follow-ups

- **Target guest not implemented**: no NixOS image pin, no NixOS configuration, no
  T3 Code server or OpenCode V2. The project is not yet rebuildable to the intended
  state (`README.md` "Fresh-start procedure", steps 5–7).
- **T3 Code / OpenCode research concluded as a design, not verified in code**: the
  selected headless `t3 serve` + OpenCode-driver deployment is in
  `docs/nixos-agent-dev-design.md` §2. Package availability, units, ports and
  exposure still need supported-doc confirmation at implementation.
- **Secrets are a selected design, not implemented**: SOPS + age as the common
  encrypted-Git source (chosen over `git-crypt`), with per-context age identities and
  an operator recovery copy; delivery via `sops exec-env` (Terraform), `sops-nix`
  (NixOS), root-only runtime files (containers), GitOps SOPS decryption only if
  Kubernetes. No `.sops.yaml`, encrypted file, identity or delivery path exists yet.
  Terraform sensitive variables/arguments are still plaintext in local state, so
  provider credentials stay in the process environment.
- **No zero-touch rebuild has been demonstrated**: the design's scripted age-key
  delivery (`docs/nixos-agent-dev-design.md` §5) is unproven end to end, and provider
  OAuth flows needing a human cannot satisfy it without API-key/env auth.
- **Replacement plan required** before removing either deletion guard or replacing
  the Debian guest; that plan needs its own review.
- Static IP `192.168.1.211` still depends on a Huawei DHCP reservation for MAC
  `02:ad:de:00:00:64`; the VM otherwise works only while the address is free.
- `PROXMOX_VE_INSECURE=true` remains a temporary bootstrap exception until the
  Proxmox certificate is trusted.
- Local state without locking; remote backend + locking is still pending.
- Secure Boot keys are not pre-enrolled (`pre_enrolled_keys = false`).
- No guest configuration management yet: the current guest has only `cloud-init`
  plus the manual `qemu-guest-agent` install.
