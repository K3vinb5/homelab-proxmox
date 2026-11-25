# homelab-proxmox

Terraform for the Proxmox VE 9.2 `pve` node, plus the target NixOS guest
configuration for `agent-dev`.

Current reality, stated plainly: Terraform manages one **transitional** Debian VM
(VMID 100, `agent-dev`) that was applied on 2026-11-25. The NixOS guest is
implemented as **committed work in progress on branch `nixos-agent-dev-wip`,
unapplied**: the flake pins, guest modules, SOPS ciphertext, build/bootstrap
scripts and Terraform wiring are committed and pushed there and pass source
review, but an unresolved local storage read fault makes full-file store reads
intermittently return wrong bytes, so no valid target-side artifact has been
produced, applied or booted. `main` remains at `d7ae471`, which predates this
implementation. A graphical sandbox for the agent (**XFCE on X11**, with
standard screenshot/input tooling) is a **mandatory target requirement and is
unimplemented**; no GUI runtime evidence exists.
Local private secret material is being consolidated into the repository under
`secrets/private/` (Git-ignored), one shared age identity and one encrypted
`secrets/secrets.json` — specified only; the current implementation is still the two
separate ciphertext files.
See `SPEC.md` for the target, `STATUS.md` for what is applied and blocked, and
`docs/nixos-agent-dev-design.md` for the design. This repository cannot yet rebuild
the intended guest from scratch, and the live VM is still Debian.

`SPEC.md` is the binding specification. Read it before changing anything here.

## Repository layout

| Path | Contents |
| --- | --- |
| `terraform/main.tf`, `variables.tf`, `outputs.tf`, `providers.tf`, `versions.tf` | Terraform root module (Proxmox resources) |
| `terraform/.terraform.lock.hcl` | Committed provider lock file |
| `terraform/terraform.tfstate`, `terraform/terraform.tfstate.backup` | Local state, mode 0600, Git-ignored |
| `terraform/.terraform/` | Initialized provider/backend metadata, Git-ignored |
| `flake.nix`, `flake.lock` | Pinned NixOS inputs; `agent-dev-image` (minimal first boot) and `agent-dev` (full) |
| `nix/` | Guest modules and both host configurations (committed WIP on `nixos-agent-dev-wip`, unapplied) |
| `inventory/` | Non-secret guest facts and `agent` SSH public key, shared by NixOS and Terraform |
| `secrets/terraform.env`, `secrets/agent-dev.yaml` | **Current implementation** (SOPS ciphertext only): Terraform env (operator) and guest secrets (operator + guest). Replaced by the target layout below |
| `secrets/secrets.json` (target), `secrets/private/` (target) | Target layout: one SOPS-encrypted flat JSON with every homelab provider credential, and all local private/plaintext inputs such as `age-key.txt`, to be Git-ignored. Not created or migrated yet |
| `tools/build-agent-dev.sh`, `tools/bootstrap-agent-dev.sh` | Integrity-gated image build; later SSH-stdin age key plus full switch |
| `build/` | Git-ignored build output; currently no valid artifact |
| `docs/nixos-agent-dev-design.md` | Selected NixOS provisioning, tooling, secrets and bootstrap design (implementation committed on `nixos-agent-dev-wip`, blocked and unapplied) |
| `SPEC.md`, `STATUS.md` | Intended state, observed state |

All Terraform commands are run from the repository root with
`terraform -chdir=terraform ...`.

## Target architecture (committed WIP on `nixos-agent-dev-wip`, unapplied)

| Layer | Owns |
| --- | --- |
| Terraform (`terraform/`) | Proxmox VM hardware, disks, NICs, the pinned image artifact, deletion protection — no cloud-init in the target |
| NixOS configuration (`flake.nix`, `nix/`) | Guest OS, packages, configuration files, users, enabled/running services, including the MAC-matched static network |
| SOPS + age (`.sops.yaml`, `secrets/`) | Common encrypted-secrets source in Git for Terraform credentials, NixOS guests, containers, and Kubernetes, using **one shared age identity** and one encrypted file; plaintext never in Nix store, cloud-init, state, or logs |

Required default guest tools: **T3 Code server** and **OpenCode V2**, with
provider-ready non-secret configuration in Git. The WIP modules committed on
`nixos-agent-dev-wip` configure OpenCode 2.3.0 and `t3 serve` on loopback
`127.0.0.1:3773` with a managed policy; they are source only, not running
anywhere. Distribution choice for any VM other than `agent-dev` is deferred.

Mandatory graphical sandbox (**unimplemented**, design §2a): a standard lightweight
**XFCE desktop on X11** — a normal XFCE session with its session bus, plus standard
screenshot and input tools — so the agent can launch GUI apps, click/type, and
capture screenshots over SSH. No KDE/Plasma is used. Exact display-manager,
autologin/console and remote-access Nix wiring must be verified against the pinned
nixpkgs during implementation; none of it is claimed to work today. Browsers and
framework runtimes are added as needed through Nix. The previous
Xvfb + Openbox + optional `x11vnc` direction is **rejected**.

## Pinned versions

- Terraform CLI: `1.17.2` (`~/.local/bin/terraform`), archive
  `terraform_1.17.2_linux_amd64.zip` sha256
  `e6f16b2f0b137ee5729caa8c4e79a3bae4ee261acd198a1fcfa8584a6296605b`
  (verified against `releases.hashicorp.com/terraform/1.17.2/terraform_1.17.2_SHA256SUMS`).
- Provider: `bpg/proxmox` `0.123.1` (exact), lock file committed.
- Transitional guest image (current applied state only, not the target):
  `debian-13-genericcloud-amd64-20261123-2671.qcow2`
  - URL: https://cloud.debian.org/images/cloud/trixie/20261123-2671/debian-13-genericcloud-amd64-20261123-2671.qcow2
  - sha512: `76488ba3bea2349cc595fedad7748b8ba98d6b36da398eaf2bbbae3db896ba1017d4ff41cd277926784cef2c1c11145a0d600f9b4afde9b8f174d698db0cda03`
  - from https://cloud.debian.org/images/cloud/trixie/20261123-2671/SHA512SUMS
  - Proxmox re-verifies the same sha512 during download (`checksum_algorithm = "sha512"`).
- NixOS source inputs (committed WIP on `nixos-agent-dev-wip`): nixpkgs
  `619c39f6eac5d1ed6b8f073a9414baf7034b2356`, sops-nix
  `d5abe5e53200ad48254e8e6bd95e6cef94e66577` (nixpkgs follows).
- Guest tools in that revision: OpenCode `2.3.0`, T3 Code `0.1.8`; the configured
  model id is `neuralwatt/mimo-v2.6-pro`.
- NixOS image artifact: **none**. `tools/build-agent-dev.sh` is wired to pin and
  record the sha256, but an unresolved local storage read fault (intermittent wrong
  full-file reads) blocks the build; the previous artifact was quarantined (see
  `STATUS.md`, evidence 12 and 15). No `latest` reference is acceptable.
- SSH keypair: `~/.ssh/homelab_agent_dev_ed25519` (ed25519, no passphrase),
  fingerprint `SHA256:hB1NG8KYzHDYYJn8KswI9Jcpco5qR5+TRkknYc1TQKI`.
  Only the `.pub` is read by Terraform (current) and by the NixOS configuration
  (target); the private key stays on this desktop.

## Prerequisites

1. Credentials for the current implementation: `~/.config/proxmox/terraform.env`
   (mode 0600) exporting `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`,
   `PROXMOX_VE_INSECURE`; Terraform never reads this file itself, the shell exports
   it. The **target** removes this home-directory dependency: the same values are
   read from `secrets/secrets.json` through `sops exec-env`, using the shared
   identity at `secrets/private/age-key.txt` (Git-ignored). Not migrated yet.
2. `192.168.1.211` free on the LAN and **reserved on the Huawei router** for
   MAC `02:ad:de:00:00:64`.
3. `~/.local/bin` on `PATH`.
4. Terraform initialized in `terraform/` (`terraform -chdir=terraform init`), so
   provider metadata exists under `terraform/.terraform/`.

## Safe commands

Never echo the token: export it into the shell once. Everything runs from the
repository root.

```sh
cd ~/Projects/homelab-proxmox
set -a; . ~/.config/proxmox/terraform.env; set +a
```

### Inspect and plan (safe, current)

```sh
terraform -chdir=terraform init -input=false -lockfile=readonly
terraform -chdir=terraform fmt -check -diff
terraform -chdir=terraform validate
terraform -chdir=terraform plan -detailed-exitcode -input=false -out=/tmp/opencode/agent-dev.tfplan
# 0 = no changes, 2 = changes pending, 1 = error
terraform -chdir=terraform show -no-color /tmp/opencode/agent-dev.tfplan > /tmp/opencode/homelab-proxmox-plan.txt
```

Notes on flags and paths:

- `-lockfile=readonly` is an **`init`-only** flag. `terraform plan` does not accept
  it (`flag provided but not defined: -lockfile` on 1.17.2). Keep the lock file
  untouched by initializing with `-lockfile=readonly` and checking
  `sha256sum terraform/.terraform.lock.hcl` before and after a plan.
- State lives at `terraform/terraform.tfstate`; `-chdir=terraform` is what makes
  every subcommand look there. Running `terraform plan` from the repository root
  without `-chdir` finds no configuration.

### Apply (separate approval only)

```sh
terraform -chdir=terraform apply /tmp/opencode/agent-dev.tfplan
```

Apply is not part of this repository's routine checks. Initial applies,
replacement, and destruction require explicit user review.

### State backup

State contains the full VM/cloud-init model. Back it up without printing it:

```sh
umask 077
mkdir -p /tmp/opencode/homelab-proxmox-evidence
cp -p terraform/terraform.tfstate /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.$(date +%Y%m%dT%H%M%S)
chmod 600 /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.*
sha256sum terraform/terraform.tfstate /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.*
```

`sha256sum` output is safe to record; never `cat` the state.

## NixOS source checks (static — artifact build blocked)

Recorded in evidence 09–14 and the implementation review. These are
**source/static acceptance only**: no image, boot, guest or service has been
verified.

| Check | Result |
| --- | --- |
| Independent reviewer, NixOS/secrets/tools scope | PASS after corrections |
| `nix fmt -- --check .` | exit 0 |
| `nix flake check` | exit 0 |
| `bash -n tools/*.sh` | ok |
| `shellcheck tools/*.sh` | no findings |
| `sops filestatus` on both ciphertext files | `{"encrypted":true}` |
| T3 managed-policy `policy check` | passed (pinned `t3code` 0.1.8) |
| OpenCode config acceptance | pinned 2.3.0 parses it; model id `neuralwatt/mimo-v2.6-pro` |
| `git diff --check` | clean |

`tools/build-agent-dev.sh` is designed to refuse publication when a read is bad,
so a failing build is an integrity signal, not a retry prompt. Do not upload,
repair or boot the quarantined store path.

## Fresh-start procedure (target — blocked, do not treat as executable)

Ordered path from an empty host or replacement VM to the intended NixOS guest.
Steps marked **BLOCKED** are unfinished work, and that is why this project is not
yet rebuildable.

1. **Prepare the Proxmox node** — as in `SPEC.md` "Verified Proxmox baseline":
   node `pve`, `local` storage accepting `import` content, `local-lvm`, `vmbr0`,
   API token `terraform@pve!provider` in `~/.config/proxmox/terraform.env` (0600).
2. **Prepare the desktop** — Terraform `1.17.2` in `~/.local/bin`, the dedicated
   SSH keypair, and a Huawei DHCP reservation for `02:ad:de:00:00:64` /
   `192.168.1.211`.
3. **Clone and initialize** —
   `git clone <repo> && cd homelab-proxmox && terraform -chdir=terraform init`.
4. **Recover state if replacing** — restore the newest 0600 state backup to
   `terraform/terraform.tfstate` before planning; never start from a fresh empty
   state over existing resources. Any state migration is an explicit-review
   operation.
5. **BLOCKED — build and pin the image artifact** — `tools/build-agent-dev.sh`
   builds the `qemu-efi` image from the pinned flake and publishes
   `build/agent-dev.qcow2` only after its integrity gates pass. It cannot currently
   produce a valid artifact: full-file reads on this host intermittently return bytes
   that do not match the registered NAR hash, and the corrected clean build failed
   with an `hwdb.bin` mismatch that a later recheck did not reproduce
   (`STATUS.md`, evidence 12 and 15). The original qcow2 and stale build links were
   quarantined/removed; do not upload, patch or boot them.
6. **BLOCKED — host storage health before any rebuild** — read-only diagnostics are
   complete (evidence 13–15). No failing-NVMe evidence was found: SMART is healthy
   (no critical warning, `media_errors=0`, error-log entries 0, spare 100%, 11% used,
   self-test success) and root ext4 `errors_count=0`; kernel logs show no NVMe I/O,
   reset, timeout or MCE/EDAC errors this boot. The evidence-15 recheck shows the
   store paths match their registered NAR hashes, but one frozen image inode has
   yielded six different raw SHA256 values, so the stored content is intact while the
   read path is still unreliable and the cause is unexplained. This does not exclude
   RAM/IMC/PCIe or unlogged ext4 damage. No store deletion, memtest,
   `fsck` or reboot has been approved or performed. No valid image build should be
   attempted on this host yet: the next explicit choices are Memtest86+ (separate
   reboot approval) or a comparison build on another trusted Linux machine, with any
   NVMe long self-test/offline fsck as separate reviewed operations. A verified
   artifact and a clean rebuild are prerequisites for step 8.
7. **PARTIAL — secrets are still the two-file implementation** — `.sops.yaml` plus
   `secrets/terraform.env` and `secrets/agent-dev.yaml` are committed and pass
   `sops filestatus`. The **target** is one shared age identity and one encrypted
   `secrets/secrets.json` (flat JSON, holding every homelab provider credential —
   initially Proxmox and Neuralwatt), with all local private/plaintext material
   consolidated under `secrets/private/`. That consolidation is specified but **not
   implemented**: it needs a trusted SOPS binary and a reviewed migration, the
   ciphertext file does not exist, and `secrets/private/` is not yet created (its
   ignore rule does exist as of `ad8ae74`). Initial secret values remain human-held
   inputs; the private material has
   not yet been independently backed up. Non-secret provider settings stay in
   plaintext Git; Terraform sensitive values would still be plaintext in local state,
   so provider credentials stay in the process environment.
8. **Review the artifact and the plan** — the artifact gate must pass, then
   `fmt`/`validate` and the plan from the repository root as shown above, with user
   review of the diff and of `192.168.1.211`. A normal plan/apply is not the
   cutover path (see below).
9. **Cut over with the reviewed A/B/C sequence** — then verify the base guest
   from inside: guest agent address reported by the API, `agent` sudo/DNS/HTTPS,
   OpenSSH active, a follow-up plan reporting no drift, and deletion guards still
   enforced.
10. **Bootstrap the full configuration** — `tools/bootstrap-agent-dev.sh` installs
    the guest age identity over SSH stdin into `/var/lib/sops-nix/key.txt` (root
    0600) and switches to `.#agent-dev`. Then verify T3/OpenCode are active. T3
    needs a **one-time** desktop `Add Environment -> SSH` to
    `agent@192.168.1.211`; later rebuilds pair automatically over SSH. Host keys are
    TOFU (`accept-new`), so a rebuild needs `--replace-host-key` to drop the stale
    entry.
11. **Keep both deletion guards** (`protection = true`,
    `lifecycle { prevent_destroy = true }`) in every commit except the two reviewed
    cutover commits, and re-assert them in step C.
12. **BLOCKED — prove the graphical sandbox** — the mandatory GUI gate has no
    evidence yet. As `agent`, confirm the **XFCE on X11** session is active with its
    session bus, launch a simple GUI application, synthesize a harmless input and
    observe its effect, capture a non-blank screenshot artifact, and confirm a
    session/service restart plus an idempotent Nix redeploy retain the declared GUI
    configuration. Exact display-manager/autologin/console and any remote-access
    wiring must be verified against the pinned nixpkgs during implementation.

The final system cannot be called complete, and this project cannot be called
rebuildable, until steps 5–12 pass — including GUI runtime evidence. Static checks
alone are never sufficient for the graphical requirement.

### Cutover sequence A/B/C (reviewed checkpoints, none executed)

Prerequisites: a verified artifact and a passing artifact gate, plus user review of
`192.168.1.211`. A normal `terraform apply` is **forbidden** for the initial
cutover: bpg plans `disk.import_from` changes in place, and a single replacement
apply would stop the old VM and then fail deletion because Proxmox `protection` is
still enabled. No direct API writes and no state surgery are permitted.

- **A — lower Proxmox protection, update only.** On a dedicated cutover commit,
  Terraform must match the live Debian configuration except
  `vm_protection_enabled = false`, with `prevent_destroy = true` unchanged. Require
  a saved plan with **0 destroys** and only that protection update, apply it, then
  confirm the guard state with a follow-up plan (not an API write).
- **B — replace the VM from a saved plan.** On a second commit, restore the NixOS
  Terraform configuration and temporarily set `prevent_destroy = false`. Create the
  explicit plan with `-replace=proxmox_virtual_environment_vm.agent_dev` and inspect
  it: exactly the `agent-dev` VM delete+create, the old Debian download deletion,
  the new Nix image creation, and no other resource. Apply **only that saved plan
  file**.
- **C — restore guards.** On a third commit, restore the final configuration
  (`protection` default true, `prevent_destroy = true`), apply the in-place
  protection restore, then require `plan -detailed-exitcode` to report no changes.

Why not one apply: Proxmox refuses to delete a protected VM, so the replacement
would stop the guest first and then abort at the delete. Step A is what makes the
later replacement deletable; step C is what restores the guard. No step A/B/C has
been executed, and the live VM remains Debian.

## Historical record: transitional Debian bootstrap (executed 2026-11-25)

Everything in this section describes how the **current Debian guest** was created
before the 2026-11-25 relocation of the Terraform files into `terraform/`. It is
kept as evidence, not as a rebuild procedure, and it is not the target design.
Commands below were executed from the repository root, when `main.tf` and
`terraform.tfstate` sat at the root; they now live at `terraform/main.tf` and
`terraform/terraform.tfstate`, so add `-chdir=terraform` to re-run anything today.

Phase 1 deliberately used `wait_for_ip { disabled = true }` because the pinned
Debian image has no `qemu-guest-agent` (official manifest: 322 packages,
`cloud-init` present, `qemu-guest-agent` absent). The apply returned with
`ipv4_addresses`, `ipv6_addresses`, `network_interface_names` and `mac_addresses`
empty — expected, not a failure. `2 added, 0 changed, 0 destroyed`.

Phase 1 guest fixup, ordinary SSH from this desktop (no host root SSH, no
snippets, no Terraform provisioners, no private key in state):

```sh
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 'cloud-init status --long'
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 \
  'sudo apt-get update && sudo apt-get install -y qemu-guest-agent && sudo systemctl enable --now qemu-guest-agent'
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 \
  'systemctl is-active qemu-guest-agent && sudo -n true && echo sudo-ok'
```

Static networking needed no `cicustom` snippet: Proxmox writes a nocloud v1 network
config containing the NIC MAC address, and cloud-init's netplan renderer matches
that MAC when it writes `/etc/netplan/50-cloud-init.yaml`.

Phase 2 restored `agent { wait_for_ip { ipv4 = true; cidrs = [var.lan_cidr] } }`
and re-planned: `0 added, 1 changed, 0 destroyed`, no replacement or hardware
change. A following `plan -detailed-exitcode` exited 0 with no changes, and state
held `ipv4_addresses = [["127.0.0.1"], ["192.168.1.211"]]` plus
`network_interface_names = ["lo", "eth0"]`.

`terraform plan -destroy` was used as a non-executing guard test and failed with
`prevent_destroy`, as required.

## Current limitations

- **Target guest unapplied and its artifact blocked.** The guest is Debian. The
  WIP NixOS source is committed on `nixos-agent-dev-wip` and passes source review,
  but a local Nix store
  integrity failure blocks the image, so steps 5–7 of the fresh-start procedure
  remain blocked and nothing target-side has booted.
- **GUI sandbox is mandatory and unimplemented.** `agent-dev` must let the agent
  build and drive GUI applications over SSH (launch apps, synthesize input, capture
  screenshots). A standard lightweight **XFCE desktop on X11** with its session bus
  and standard screenshot/input tools is the selected stack
  (`docs/nixos-agent-dev-design.md` §2a, `SPEC.md` D9); no KDE/Plasma, and
  Xvfb + Openbox + `x11vnc` are rejected. Nothing is implemented, the exact
  display-manager/autologin/remote-access wiring is unverified, static/build work is
  still blocked by the desktop storage read fault, and no GUI runtime evidence
  exists. The system must not be called complete without it.
- **Host storage read fault is an open blocker; store content is intact.**
  NAR/content mismatches were observed on unrelated store paths and the corrected
  clean build failed on `hwdb.bin`, but the evidence-15 recheck found those paths
  match their registered NAR hashes while one frozen image inode yielded six
  different raw SHA256 values — so full-file reads intermittently return wrong bytes
  and the cause is unexplained. Do not delete or repair the store, and do not build on
  this host yet or trust a single large-file hash from it (the `21d2bc44` sidecar is
  invalid). Read-only diagnostics are complete (evidence 13–15) and found no
  failing-NVMe evidence: SMART is healthy, root ext4 has zero errors, and this boot
  has no NVMe I/O, reset, timeout or MCE/EDAC errors. That does not exclude RAM/IMC/
  PCIe faults or unlogged ext4 damage. No hardware failure has been identified, and no
  store deletion, memtest, `fsck` or reboot has been approved or performed. Do not
  treat concurrent builds or `qemu-img` as the cause — the disposable-copy test
  excluded the latter.
- **`sda1` is a separate storage follow-up.** The ST2000DM008 media/downloads HDD has
  ext4 `errors_count=3` and a kernel `e2fsck` recommendation; it is not the build
  disk. Review it unmounted/offline as its own task; no `fsck`, repair or unmount has
  run.
- **Local state, no locking.** State is `terraform/terraform.tfstate`, mode 0600,
  Git-ignored. Do not run two applies at once; remote backend and locking are a
  deferred follow-up.
- **Secrets are still the two-file implementation; one-key/single-file is specified
  only.** SOPS + age is the chosen common encrypted-Git source
  (`docs/nixos-agent-dev-design.md` §3–§5). Today `.sops.yaml`,
  `secrets/terraform.env` and `secrets/agent-dev.yaml` are the implementation, with
  private identities outside Git. The target is **one shared age identity** and one
  encrypted `secrets/secrets.json` holding every provider credential, with all local
  private/plaintext material — especially `secrets/private/age-key.txt` — consolidated
  inside the repository and Git-ignored. That is **not implemented**: no
  `secrets/secrets.json` exists, no migration has run, and `secrets/private/` is not
  yet created. The ignore rule now exists (`ad8ae74`) and
  `git check-ignore` confirms `secrets/private/age-key.txt` is ignored. One shared key
  means anyone holding the
  VM key plus the ciphertext can decrypt every secret, including Proxmox
  credentials; the user accepts that cost for simplicity. No identity has been
  deployed to a guest, and the private material is not independently backed up yet.
- **Terraform state can hold plaintext.** Sensitive variables and sensitive resource
  arguments are plaintext in local state; provider credentials must stay in the
  process environment, never become resource/state inputs.
- **Self-signed certificate.** `PROXMOX_VE_INSECURE=true` is a temporary bootstrap
  exception and must be removed once certificate trust is configured.
- **Static IP not yet reserved.** `192.168.1.211` must be confirmed unused and
  reserved on the Huawei router, otherwise the VM risks a conflict.
- **No root SSH.** The provider uses only the API token; no SSH-backed provider
  operations are configured.
- **Single node.** Everything is pinned to `node_name = "pve"`; there is no
  cluster, HA, or migration support here.
- **Cloud-init only in the current guest.** The pinned Debian genericcloud build
  ships `cloud-init` but not `qemu-guest-agent`; that gap is historical context for
  the two-phase record above. The target image has no cloud-init at all.
- **Secure Boot keys not pre-enrolled** on the EFI disk (`pre_enrolled_keys =
  false`) so unsigned out-of-tree modules remain loadable.
- **`proxmox_vm` is deliberately not used**: the provider docs for 0.123.1 mark it
  `DO NOT USE` (experimental Plugin Framework PoC). The stable
  `proxmox_virtual_environment_vm` resource is used; the current
  `proxmox_download_file` is transitional and the design replaces it with
  `proxmox_virtual_environment_file` (local upload) for the self-built image.
