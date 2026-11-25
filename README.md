# homelab-proxmox

Terraform for the Proxmox VE 9.2 `pve` node, plus the target NixOS guest
configuration for `agent-dev`.

Current reality, stated plainly: Terraform manages one **transitional** Debian VM
(VMID 100, `agent-dev`) that was applied on 2026-11-25. The intended target is
NixOS for that guest, with Terraform owning only the Proxmox resources. The NixOS
configuration and the NixOS image pin are **not implemented**; the selected
provisioning, tooling and secrets design is recorded in
`docs/nixos-agent-dev-design.md` and is not yet built. See `SPEC.md` for the target
and `STATUS.md` for what is actually applied, verified, and still open. This
repository cannot yet rebuild the intended guest from scratch.

`SPEC.md` is the binding specification. Read it before changing anything here.

## Repository layout

| Path | Contents |
| --- | --- |
| `terraform/main.tf`, `variables.tf`, `outputs.tf`, `providers.tf`, `versions.tf` | Terraform root module (Proxmox resources) |
| `terraform/.terraform.lock.hcl` | Committed provider lock file |
| `terraform/terraform.tfstate`, `terraform/terraform.tfstate.backup` | Local state, mode 0600, Git-ignored |
| `terraform/.terraform/` | Initialized provider/backend metadata, Git-ignored |
| `docs/nixos-agent-dev-design.md` | Selected NixOS provisioning, tooling, secrets and bootstrap design (not implemented) |
| NixOS configuration | Not yet added |
| `SPEC.md`, `STATUS.md` | Intended state, observed state |

All Terraform commands are run from the repository root with
`terraform -chdir=terraform ...`.

## Target architecture (not implemented)

| Layer | Owns |
| --- | --- |
| Terraform (`terraform/`) | Proxmox VM hardware, disks, NICs, the pinned image artifact, deletion protection — no cloud-init in the target |
| NixOS configuration (to be added) | Guest OS, packages, configuration files, users, enabled/running services, including the MAC-matched static network |
| SOPS + age (selected design) | Common encrypted-secrets source in Git for Terraform credentials, NixOS guests, containers, and Kubernetes; plaintext never in Nix store, cloud-init, state, or logs |

Required default guest tools: **T3 Code server** and **OpenCode V2**, with
provider-ready non-secret configuration in Git. The selected deployment and
secrets design is in `docs/nixos-agent-dev-design.md`; it is not implemented, and
exact service units, ports and exposure are still to be taken from supported docs.
Distribution choice for any VM other than `agent-dev` is deferred.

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
- NixOS image: **not pinned yet**. The design builds it from an exact nixpkgs
  revision and records the artifact checksum before use (design §1); no `latest`
  reference is acceptable.
- SSH keypair: `~/.ssh/homelab_agent_dev_ed25519` (ed25519, no passphrase),
  fingerprint `SHA256:hB1NG8KYzHDYYJn8KswI9Jcpco5qR5+TRkknYc1TQKI`.
  Only the `.pub` is read by Terraform (current) and by the NixOS configuration
  (target); the private key stays on this desktop.

## Prerequisites

1. Credentials file `~/.config/proxmox/terraform.env` (mode 0600) exporting
   `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`.
   Terraform never reads this file itself; the shell exports it.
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
5. **BLOCKED — pin the NixOS image** — the design selects a self-built EFI qcow2
   from the guest flake, uploaded via `proxmox_virtual_environment_file` and
   imported into the VM (`docs/nixos-agent-dev-design.md` §1). Not done: no flake,
   no pinned nixpkgs revision, no recorded artifact checksum, and `terraform/main.tf`
   still downloads Debian.
6. **BLOCKED — author the NixOS guest configuration** — base guest configuration
   per `SPEC.md` plus the required OpenCode V2 and T3 Code defaults (design §2).
   Package availability in the pinned nixpkgs revision and the exact service
   definitions are unverified; take them from supported docs, do not guess.
7. **BLOCKED — secrets** — SOPS + age is the selected common encrypted-Git source
   (design §3–§5): `sops exec-env` for Terraform, `sops-nix` into `/run/secrets` for
   NixOS, root-only runtime files for containers, GitOps SOPS decryption only if
   Kubernetes is later chosen. Nothing exists yet — no `.sops.yaml`, no encrypted
   files, no age identities, no scripted key delivery. Initial secret values and the
   operator recovery key remain external inputs. Non-secret provider settings stay in
   plaintext Git; Terraform sensitive values would still be plaintext in local state,
   so provider credentials stay in the process environment.
8. **Review the plan** — `fmt`/`validate`/`plan` from the repository root as shown
   above, then user review of the diff and of `192.168.1.211`.
9. **Apply, then verify from inside the guest** — guest agent address reported by
   the API, `agent` sudo/DNS/HTTPS, OpenSSH and T3/OpenCode services active, a
   follow-up plan reporting no drift, and deletion guards still enforced.
10. **Keep both deletion guards** (`protection = true`,
    `lifecycle { prevent_destroy = true }`) through every step. Replacing the guest
    requires a separate inspection of the plan that removes them.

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

- **Target guest not implemented.** The guest is Debian; the NixOS image pin,
  NixOS configuration, and both required default tools are absent. Steps 5–7 of the
  fresh-start procedure are blocked.
- **Local state, no locking.** State is `terraform/terraform.tfstate`, mode 0600,
  Git-ignored. Do not run two applies at once; remote backend and locking are a
  deferred follow-up.
- **Secrets design is selected, not implemented.** SOPS + age is the chosen common
  encrypted-Git source (`docs/nixos-agent-dev-design.md` §3–§5), including the
  scripted age-key bootstrap. Nothing exists yet: no `.sops.yaml`, encrypted files,
  age identities, or delivery path (Terraform env injection, `sops-nix`, container
  runtime files, Kubernetes GitOps decryption). Do not assume any is in place.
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
