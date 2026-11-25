# STATUS

Last executed: 2026-11-25. Machine: desktop → Proxmox VE 9.2.41 `pve` at
`https://192.168.1.210:8006/`.

Current target: a **NixOS graphical agent sandbox** on `agent-dev`, configured from
Git, with T3 Code server + OpenCode V2 by default, SOPS-based secrets, and a
**mandatory** virtual X11 desktop the agent can drive over SSH (Xvfb + Openbox with
screenshot/input automation). That target exists as **committed WIP source on
`nixos-agent-dev-wip`, unapplied**: source review and static checks pass, but a
local Nix store integrity failure blocks the image artifact, so no valid target-side
artifact has been produced, applied or booted. **The GUI requirement is mandatory
and unimplemented; no GUI runtime evidence exists.**
This file records what was actually executed and verified, and separates that from
source-only acceptance. Terraform files live in `terraform/` and every command runs
from the repository root as `terraform -chdir=terraform ...`.

## 2026-11-25 — NixOS implementation (committed WIP, unapplied)

Work is committed and pushed on branch `nixos-agent-dev-wip`; `main` remains at
`d7ae471`. **No Proxmox or guest change occurred during this work** and nothing was
applied; the live VM is still the Debian guest described below.

Committed on that branch:

- `flake.nix` / `flake.lock` pin nixpkgs
  `619c39f6eac5d1ed6b8f073a9414baf7034b2356` and sops-nix
  `d5abe5e53200ad48254e8e6bd95e6cef94e66577`; outputs `agent-dev-image` (minimal,
  secret-free first boot) and `agent-dev` (full, sops-nix + T3).
- `inventory/agent-dev.json` + `inventory/agent-dev.pub`.
- `.sops.yaml` plus ciphertext `secrets/terraform.env` and `secrets/agent-dev.yaml`.
- `nix/modules/base.nix`, `opencode.nix`, `t3code.nix` and both host files;
  OpenCode 2.3.0 configuration with model `neuralwatt/mimo-v2.6-pro`; T3
  `t3 serve` on loopback `127.0.0.1:3773` with a managed policy.
- `tools/build-agent-dev.sh`, `tools/bootstrap-agent-dev.sh`.
- Terraform HCL wired to `build/agent-dev.qcow2`, the inventory, a content-hashed
  file upload, no cloud-init and `replace_triggered_by`.

### Source acceptance — PASS (static only)

Independent reviewer PASS for the NixOS, secrets and tools source scope after
corrections.

| Check | Result |
| --- | --- |
| `nix fmt -- --check .` | exit 0 |
| `nix flake check` | exit 0 |
| `bash -n tools/*.sh` | ok |
| `shellcheck tools/*.sh` | no findings |
| `sops filestatus` on both ciphertext files | `{"encrypted":true}` |
| T3 managed-policy `policy check` | passed earlier (pinned `t3code` 0.1.8) |
| OpenCode config acceptance | pinned 2.3.0 parses it; model id `neuralwatt/mimo-v2.6-pro` |
| `git diff --check` | clean |

This is **not** runtime acceptance: no image was booted, no guest was contacted, and
no T3/OpenCode service or provider-authenticated request ran.

### Publication — committed and pushed (WIP branch)

| Check | Result |
| --- | --- |
| Branch | `nixos-agent-dev-wip`, created from `main` at `d7ae471` |
| Commits | `Implement NixOS agent configuration (WIP)`, then a documentation-only publication record |
| Staged scope | 22 intended source/docs files; no build output, state, plan, plaintext env or private key |
| `git diff --cached --check` | clean |
| Remote head `refs/heads/nixos-agent-dev-wip` | equals local HEAD |
| `main` local and remote | unchanged at `d7ae471` |

Publishing the branch changed no infrastructure state: no apply, destroy, build,
upload or boot. The artifact blocker is unchanged.

### Artifact/build — BLOCKED (local Nix store integrity)

- The original qcow2 (`08dd…-nixos-disk-image`) is **quarantined**: its content no
  longer matches the NAR hash Nix registered. Stale `build/agent-dev-image`,
  `build/agent-dev.qcow2` and its sidecar were removed so nothing can pick it up.
- NAR/content mismatches also occur on unrelated store paths. The corrected clean
  build failed with an `hwdb.bin` hash mismatch (registered
  `sha256-oPMOSlO…` vs computed `sha256-tvZD+L…`). Evidence 12.
- `qemu-img` did not cause it: the disposable-copy test showed `info`/`check` are
  read-only. Concurrent builds are **not** established as the root cause.
- Read-only host storage diagnostics are **in progress** (evidence 13). No hardware
  failure is proven. No store deletion, memtest, `fsck` or reboot has been approved
  or performed.
- No valid image artifact and no valid replacement plan exists today.

### Terraform — wired, never applied

The HCL uses the local artifact, the inventory, a content-hashed upload, no
cloud-init and `replace_triggered_by`. Verified bpg 0.123.1 behaviour: a
`disk.import_from` change is otherwise planned in place, and a **first-time create**
of the image resource does not activate `replace_triggered_by`; the initial cutover
therefore requires an explicit reviewed `-replace`. A normal apply is **forbidden**
for the initial cutover even after the artifact is fixed: it would stop the guest
and then fail at the delete because Proxmox `protection` is still enabled.

All Terraform plans from evidence 11 are **provisional/invalid** because the
artifact they pinned was quarantined. The required three-apply cutover (A/B/C) is
documented in `README.md`; none of it has been executed. There was no direct API
write and no state surgery.

## 2026-11-25 — Graphical sandbox requirement recorded (documentation only)

No code, Nix store/artifact, Terraform, VM or Proxmox change. Only `SPEC.md`,
`STATUS.md`, `README.md` and `docs/nixos-agent-dev-design.md` were updated, to record
a requirement the user has now made explicit.

- **Mandatory:** `agent-dev` is a graphical sandbox. The agent must build
  applications and drive/test their GUIs over SSH — launch apps, synthesize input,
  observe effects, and capture screenshots. This is a hard acceptance requirement,
  not an optional later extra.
- **Selected lightest direction** (design §2a, `SPEC.md` D9): persistent virtual
  X11 session with Xvfb; Openbox as window manager; `xdotool`-style X11 input
  automation; `maim`-style screenshot capture; only necessary session support
  (e.g. `dbus`/`Xauthority`); optional `x11vnc` bound to `127.0.0.1` only behind an
  SSH tunnel. Browsers/framework runtimes are added as needed through Nix. This
  replaces the earlier XFCE + RDP suggestion; no full DE is selected.
- **Acceptance now requires runtime GUI evidence:** session active as `agent`; a
  simple GUI app launches; a harmless synthesized input has an observable effect; a
  non-blank screenshot artifact is captured; optional VNC is loopback-only; session/
  service restart and idempotent Nix redeploy retain the configuration.
- **Status: unimplemented, no evidence.** Exact NixOS option/package/service wiring
  is unverified and must be confirmed against the pinned nixpkgs during
  implementation. Static/build work remains blocked by the previously documented
  desktop Nix store integrity failure (evidence 12–13); no GUI runtime evidence
  exists. The current live VM was not inspected for this change.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors (docs only) |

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
  provider credentials). Availability was unverified at research time; later source
  checks confirmed packages OpenCode 2.3.0 and T3 0.1.8, without runtime proof.
- **Secrets**: SOPS + age selected (`git-crypt` rejected). Per-context age
  identities, public recipients in `.sops.yaml`, private keys outside Git with an
  operator recovery copy. Delivery: `sops exec-env` (Terraform), `sops-nix`
  (`/run/secrets`), root-only runtime files (containers), GitOps SOPS decryption only
  if Kubernetes is later selected.
- **Key bootstrap**: scripted SSH-stdin delivery to a fresh guest, then code-driven
  `nixos-rebuild`/service activation. Initial values and the operator recovery key
  stay external, human-held.

Still unverified at that point: first boot on this PVE/OVMF, `import_from`-change
replacement semantics, package presence/versions, exact T3/OpenCode
units/ports/exposure/client auth, end-to-end scripted key delivery,
OAuth-versus-API-key readiness, and any zero-touch rebuild. The source items are
partly covered by the later implementation section above; every runtime item is
still unverified.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors |

## Decisions recorded (2026-11-25)

Recorded in `SPEC.md`; none of the target items below is applied, though source
now exists as committed WIP on `nixos-agent-dev-wip` where noted:

- Only `agent-dev` targets NixOS; other VM distro choices are deferred.
- Terraform owns Proxmox resources; the NixOS configuration owns the guest OS,
  packages, files, users, and enabled services.
- The Debian VM and its two-phase bootstrap are transitional/historical. Debian is
  not preserved or used for the target; `agent-dev` is disposable for
  testing/replacement/deletion.
- Both deletion guards stay until a separately inspected replacement plan; no
  apply/destroy has been performed.
- T3 Code server and OpenCode V2 are required default tools in the target guest,
  with non-secret provider configuration in Git. The selected deployment — headless
  `t3 serve`, with T3's OpenCode driver so OpenCode owns provider credentials — is in
  `docs/nixos-agent-dev-design.md` §2. The committed WIP source specifies loopback
  `t3 serve` on 3773 and a managed policy; runtime remains unverified.
- A graphical agent sandbox is **mandatory** (`SPEC.md` D9, design §2a): Xvfb virtual
  X11 screen + Openbox window manager, `xdotool`-style input, `maim`-style
  screenshots, optional loopback-only `x11vnc`; no full DE, RDP rejected. Design
  only — unimplemented, no runtime evidence.
- SOPS + age is the **selected** common encrypted-Git secrets source (not
  `git-crypt`), scoped beyond the guest to Terraform provider credentials and future
  container/Kubernetes VMs. Per-platform delivery and the scripted age-key bootstrap
  are specified in `docs/nixos-agent-dev-design.md` §4–§5, exist partly in WIP
  source committed on `nixos-agent-dev-wip`, and are not deployed.
- Local Terraform backend/state remains; remote backend and locking are deferred.
  No hardening pass: `required_version`, `ignore_changes`, provider
  privileges/TLS, CI, and scanners are unchanged.

## Live VM (historical record, last verified 2026-11-25)

Transitional Debian guest as last observed; not the target and not re-inspected for
later documentation changes. The NixOS target exists only as committed WIP source on
`nixos-agent-dev-wip` and has never booted here.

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
- `09-local-toolchain.log` (mode 0600; unprivileged nix-portable v012 install and
  checksum pin, no root or system Nix)
- `10-nixos-build-secrets.log` (mode 0600; flake pins, package presence, OpenCode
  migration and acceptance, T3 policy check, SOPS ciphertext, source corrections)
- `11-terraform-nixos-plan.log`, `11-terraform-nixos-replacement-plan.txt` (mode
  0600; plan-only wiring, provisional plan, guard/`-replace` behaviour; invalidated
  by the quarantined artifact)
- `12-qcow2-integrity.log` (mode 0600; quarantined artifact forensics, disposable
  `qemu-img` test, hardened clean-build attempt blocked by `hwdb.bin` mismatch)
- `13-storage-diagnostics.log` (mode 0600; read-only storage diagnostics, in
  progress, no hardware failure proven)

Note: the first SSH readiness loop failed on a zsh quoting mistake in the retry
helper (the whole option string was passed as one `-i` argument). No
configuration changed; the loop was rerun with explicit `ssh -i ... -o ...`
arguments and connected on the first attempt of the retry
(`02-guest-wait-ssh.log`).

## Unresolved / follow-ups

- **Target guest unbuilt and unapplied**: the NixOS flake, modules, SOPS ciphertext
  and tooling are committed on `nixos-agent-dev-wip` and pass source review, but the
  local Nix store
  integrity failure blocks the image. The project is not yet rebuildable to the
  intended state (`README.md` "Fresh-start procedure", steps 5–7).
- **GUI sandbox is mandatory and unimplemented**: no Xvfb/Openbox session,
  `xdotool`/`maim` tooling or `x11vnc` exists in the configuration, and no runtime
  evidence (launch, input effect, non-blank screenshot, restart/redeploy retention)
  has been produced. Blocks completion independently of the artifact blocker; the
  exact NixOS wiring is unverified.
- **Host storage integrity blocks the build**: quarantined qcow2, unrelated NAR
  mismatches and an `hwdb.bin` failure in the clean build. Diagnosis is read-only and
  incomplete; no hardware failure is proven, and no store deletion, memtest, `fsck`
  or reboot is approved.
- **T3 Code / OpenCode exist as source, not runtime**: the committed WIP headless
  `t3 serve` (loopback 3773, managed policy, OpenCode driver) and pinned OpenCode
  2.3.0 config pass static checks, including the T3 `policy check`. No service has
  started, no guest has booted, and no provider-authenticated request has run.
- **Secrets: ciphertext exists, no deployed path**: SOPS + age remains the selected
  common encrypted-Git source (chosen over `git-crypt`). `.sops.yaml` and both
  ciphertext files pass `sops filestatus`, but no private identity is committed, no
  identity has been installed on a guest, and initial values are still external.
  Terraform sensitive variables/arguments are still plaintext in local state, so
  provider credentials stay in the process environment.
- **Manual/external rebuild gaps, not solved**: local desktop toolchain installation
  and initial secret generation are not codified; the private age recovery copy is
  external and not yet independently backed up; the one-time T3 desktop
  `Add Environment -> SSH` pairing is manual, and rebuild host-key trust is TOFU
  (`--replace-host-key` for a reused address).
- **No zero-touch rebuild has been demonstrated**: `tools/bootstrap-agent-dev.sh`
  implements the scripted SSH-stdin age-key delivery and full switch, but it has
  never been executed against a guest. Provider OAuth flows needing a human still
  cannot satisfy zero-touch without API-key/env auth.
- **Replacement cutover is planned but not executed**: the A/B/C sequence in
  `README.md` is the only permitted path for the initial cutover; a normal apply is
  forbidden. It still needs its own review, and no step has run.
- Static IP `192.168.1.211` still depends on a Huawei DHCP reservation for MAC
  `02:ad:de:00:00:64`; the VM otherwise works only while the address is free.
- `PROXMOX_VE_INSECURE=true` remains a temporary bootstrap exception until the
  Proxmox certificate is trusted.
- Local state without locking; remote backend + locking is still pending.
- Secure Boot keys are not pre-enrolled (`pre_enrolled_keys = false`).
- No guest configuration management is applied: the current guest has only
  `cloud-init` plus the manual `qemu-guest-agent` install. The NixOS configuration
  that replaces it is unbuilt and unapplied.
