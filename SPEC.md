# Proxmox Infrastructure Specification

Status: this file specifies the **intended target**. Only a transitional Debian
VM is applied today — see "Target versus current implementation". Executed
evidence, verified facts and open gaps are in `STATUS.md`; the ordered rebuild
procedure is in `README.md`.

Terraform configuration lives in `terraform/`; run every Terraform command from
the repository root with `terraform -chdir=terraform ...`.

## Target versus current implementation

| Area | Intended target (this specification) | Current implementation (transitional) |
| --- | --- | --- |
| Proxmox resources | Terraform configuration in `terraform/`, local state | Applied 2026-11-25: pinned Debian image + VMID 100 `agent-dev` |
| Guest operating system | NixOS, declared in Git | Debian 13.8 trixie from a pinned genericcloud qcow2 |
| Guest packages, files, users, services | NixOS configuration in Git; secrets via SOPS + `sops-nix` (proposal, D5) | `cloud-init` bootstrap plus one manual `apt-get install qemu-guest-agent` over SSH |
| `agent-dev` role | Disposable test target for the NixOS design | Live, deletion-protected controller VM |
| Any other VM | Distribution choice deferred — not specified | None |
| Terraform backend | Local backend for now; remote backend/locking deferred (D6) | Local `terraform/terraform.tfstate` |

Nothing in the target column is implemented. The Debian VM and its two-phase
bootstrap exist only to prove the Proxmox layer; they are historical and will be
replaced, not converted in place.

## Verified Proxmox baseline

- One standalone Proxmox VE 9.2.41 node named `pve`, API `https://192.168.1.210:8006/`.
- Intel i5-12450H, 12 logical CPUs, 31.09 GiB RAM, approximately 29.24 GiB free at inventory.
- `local` directory storage: 83.08 GiB available; `local-lvm` LVM-thin: 1754.72 GiB available.
- `vmbr0` is active on `nic0`, address `192.168.1.210/24`, gateway `192.168.1.1`.
- API authentication uses the dedicated `terraform@pve!provider` token. The token is read from `~/.config/proxmox/terraform.env` (0600), never from Git or HCL literals.
- The installed certificate is self-signed; `PROXMOX_VE_INSECURE=true` is a temporary bootstrap exception to be removed after certificate trust is configured.

## Decisions

### D1 — Only `agent-dev` targets NixOS

`agent-dev` (VMID 100) is the only VM with an OS decision. Every other VM's
distribution is deferred and must not be assumed by automation. No additional VM
is specified today.

### D2 — Ownership split: Terraform for Proxmox, NixOS for the guest

Terraform owns Proxmox resources only: VM hardware, disks, NICs, the cloud-init
seed, the image download, and deletion protection.

The NixOS configuration owns the guest operating system, packages, configuration
files, users, and enabled/running services. `cloud-init` is limited to early
bootstrap (network settings, the `agent` user, its SSH public key, SSH access)
and must not become a second package/configuration layer.

### D3 — The Debian VM is disposable and will not be preserved

The current Debian guest, its two-phase bootstrap, and the manual
`qemu-guest-agent` install are transitional/historical. Debian is not a
supported target for `agent-dev` and will not be preserved or upgraded into the
target: the guest is replaced, not migrated in place. The user treats
`agent-dev` as disposable for testing, replacement, and eventual deletion.

Even so, both deletion guards stay in place (D4) until a replacement plan has
been separately inspected and approved. This change performs no apply, destroy,
or replacement.

### D4 — Deletion guards remain until an approved replacement plan

Proxmox `protection = true` and Terraform `lifecycle { prevent_destroy = true }`
stay exactly as they are. Removing or weakening either one is an explicit-review
operation tied to a specific replacement plan, never a side effect of a guest OS
change.

### D5 — Proposed secrets design: SOPS + age as the common encrypted-Git source (not yet accepted)

Candidate design for secrets, chosen over `git-crypt`:

- Encrypted credentials (tokens, private keys, passwords) are committed to Git as
  SOPS-encrypted files, as the single common source across consumers.
- Non-secret provider settings (endpoints, model names, feature flags, service
  enablement) live in plaintext Git configuration.
- Plaintext secrets must never appear in the Nix store, in `cloud-init`, in
  Terraform state, or in logs — a requirement on the design, not a current property.
- Delivery is platform-specific (see the table below); `sops-nix` is only the NixOS
  path.

`git-crypt` is rejected as the candidate: it decrypts whole files transparently,
which encourages secrets flowing into the Nix store, and it offers no per-key
recipient workflow suited to several consumers (desktop operator, Terraform, NixOS
guests, containers, Kubernetes) rather than one guest.

Scope is cross-platform, not guest-specific. The same encrypted-Git source must
eventually serve every consumer in this project, with platform-specific delivery
still under research:

| Consumer | Candidate delivery (research, not decided) |
| --- | --- |
| Terraform CLI / Proxmox provider credentials | Environment injection into the process environment from decrypted values (today: `~/.config/proxmox/terraform.env`, 0600, outside Git) |
| NixOS guests (`agent-dev`, and any future NixOS VM) | `sops-nix` decryption at activation time |
| Standalone container-hosting VMs | Root-only runtime files on the guest, written from decrypted values |
| Kubernetes / GitOps-hosted workloads | SOPS decryption performed by the GitOps controller |

Terraform caveat, stated so nobody relies on the wrong guarantee: Terraform
sensitive variables and sensitive resource arguments are still **plaintext in local
state**, and state backups inherit that. Sensitive values must therefore be kept out
of resource arguments wherever possible; provider credentials should preferably be
supplied through the process environment (never as variables that become
resource/state inputs). This is a requirement on the future design, not a property
the current configuration provides.

Status: **proposal only**, and only a cross-platform architecture/research item.
The concrete key-bootstrap mechanism (how the age identity reaches each consumer,
and how it is recovered) is pending the active provisioning research and is not an
accepted or implemented fact. Do not build automation on it yet, do not invent a
key-distribution step, and do not read this table as approval to add secrets
handling, change credentials, or pick container/Kubernetes tooling.

### D6 — Terraform backend stays local for now

The local backend and local state remain. Remote state, external locking, and
any migration of state are deferred and require their own reviewed change. This
specification does not propose a backend block.

### D7 — No hardening pass in this change

`required_version`, provider constraints, `ignore_changes`, provider
privileges/TLS settings, CI, and scanners stay untouched. `PROXMOX_VE_INSECURE=true`
and the broad token role remain documented exceptions with their own follow-ups,
not something this change silently tightens.

### D8 — T3 Code server and OpenCode V2 are required default tools

The eventual NixOS guest must install and configure **T3 Code server** and
**OpenCode V2** by default, with provider-ready non-secret configuration
(endpoint/model selections, service enablement) managed in Git. Credentials for
those providers are secrets and follow D5.

The exact supported T3 server deployment and configuration surface is still being
researched. Until that research concludes, this document deliberately does not
name T3 flags, units, ports, or config fields — they would be guesses.

## Base guest configuration (target)

"Base guest configuration" means exactly this, with no implied extras:

1. UEFI boot (`bios = ovmf`, `machine = q35`), Secure Boot keys not pre-enrolled so
   unsigned out-of-tree modules stay loadable.
2. Networking: static `192.168.1.211/24` on `vmbr0`, gateway `192.168.1.1`, DNS
   `1.1.1.1`, MAC `02:ad:de:00:00:64` reserved on the Huawei router.
3. Non-root `agent` user with sudo and the dedicated SSH public key
   (`~/.ssh/homelab_agent_dev_ed25519.pub`); no password.
4. OpenSSH server enabled.
5. QEMU guest agent enabled, so Proxmox reports the guest address.
6. Default packages/tools and services declared in the NixOS configuration,
   including the D8 required tools.
7. Deletion protection from both Proxmox and Terraform (D4).

Guest resource sizing stays at 8 vCPU, 12 GiB RAM, 200 GiB thin system disk unless
a later change justifies otherwise.

## Resource scope

1. `proxmox_download_file` using a pinned official NixOS image, with a published
   checksum verified by Proxmox at download. The current pinned Debian image
   belongs to the transitional implementation and is not the target artifact.
2. `proxmox_virtual_environment_vm.agent_dev`: VMID 100, `local-lvm`, `vmbr0`,
   UEFI/q35, guest agent, cloud-init limited to D2's bootstrap scope.
3. Static address `192.168.1.211` requires confirmation as unused and a Huawei
   reservation before any apply.
4. No host networking changes, PCI passthrough, host reboots, storage deletion,
   migration of existing Docker services, or backups in this scope.

## Acceptance gates

### Before any apply

- From the repository root: `terraform -chdir=terraform fmt -check -diff`,
  `terraform -chdir=terraform validate`, and
  `terraform -chdir=terraform plan -detailed-exitcode -input=false` succeed.
- The plan shows only the intended resources and never prints the API token, the
  SSH private key, or a secrets value.
- The NixOS image URL and its checksum are recorded before first use.
- The user reviews the plan and confirms `192.168.1.211` or selects a replacement.

### After an approved apply

- The VM exists with the approved CPU/RAM/disk, deletion protection enabled, and a
  follow-up plan reports no drift.
- The guest boots NixOS from the declared configuration; OpenSSH and the QEMU guest
  agent are active; Proxmox API reports the expected address.
- `agent` has sudo, working DNS, and outbound HTTPS.
- T3 Code server and OpenCode V2 are installed by default with their non-secret
  provider configuration present; no plaintext secret exists in the Nix store,
  state, `cloud-init`, or logs.
- A destroy plan is still rejected by the lifecycle policy.

## Operational boundary

The agent may inspect and plan autonomously. Initial applies, replacement, and
destruction require user review. Host power, host networking,
authentication/permissions, deletion protection, state migration, and destruction
of the controller VM remain explicit-review operations even though the current
broad API role technically permits some of them.

The Debian-specific bootstrap instructions that produced today's guest are kept in
`README.md` as a historical record; they are not a target rebuild procedure.
