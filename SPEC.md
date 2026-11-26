# Proxmox Infrastructure Specification

Status: this file specifies the **intended target**. The implementation exists as static
source on branch `ansible-agent-dev`; **nothing has been deployed or booted**. Evidence 20
records 20 passing static checks, and evidence 21 records a plan of `1 to add, 1 to
change, 0 to destroy` (seed ISO plus in-place VM change, no disk replacement, no secret
values). The unified deploy path is syntax-checked only; no playbook has run against a
guest and there is no runtime GUI, provider, idempotency or rebuild proof.

History: a NixOS route was abandoned before deployment after intermittent desktop
read/hash failures (evidence 12–19). No NixOS image or runtime was delivered. That route
is not the current design and imposes no runtime dependency.

Executed evidence is in `STATUS.md`; the ordered rebuild procedure is in `README.md`; the
design rationale is in `docs/agent-dev-design.md`.

Terraform configuration lives in `terraform/`. Run every command from the repository root
through `tools/terraform`, which injects the SOPS-managed provider environment.

## Target versus current implementation

| Area | Intended target | Current implementation |
| --- | --- | --- |
| Proxmox resources | Pinned Debian image, API-only seed ISO, one protected VM, declared in `terraform/` | Source on `ansible-agent-dev`; plan 21 only, never applied |
| Guest OS | Debian 13 genericcloud plus Ansible-managed configuration | Source only; no boot of this design |
| Bootstrap | One NoCloud CIDATA ISO on `ide3`; no `initialization {}`, snippets or provider SSH | Seed ISO generated and verified locally |
| Post-boot configuration | Ansible owns packages, files, users and services | Playbooks lint/syntax-checked; never executed |
| Default tools | XFCE on X11, LightDM autologin, OpenCode 2.4.1, T3 0.1.12 on loopback | Declared in playbook/files; not running |
| Secrets | One SOPS ciphertext, controller-only decryption, one delivered key | Local static verification only |
| Terraform backend | Local backend for now; remote backend/locking deferred | Local Git-ignored state |
| Any other VM | Distribution choice deferred | None |

## Ownership split

| Layer | Owns | Does not own |
| --- | --- | --- |
| Terraform | VM hardware, disk, NIC, `ide3` CD-ROM, pinned image download, seed upload, deletion protection | Guest packages, users, services, secrets |
| Cloud-init seed | One-time `agent` user, sudo, SSH key, `python3`, `qemu-guest-agent`, static network | Any post-boot convergence |
| Ansible | Packages, configuration files, users, enabled/running services, desktop, tools, delivered credential | Proxmox infrastructure, Terraform state |
| SOPS + age | Secret encryption at rest and controller-side decryption | Guest-wide secret distribution |

Ansible runs on the desktop in a project-locked `uv` environment. The guest needs only
Python and SSH; neither Ansible nor SOPS is installed on the VM or Proxmox.

## Image and bootstrap

- Image: `debian-13-genericcloud-amd64-20261123-2671.qcow2`, pinned URL and SHA512,
  downloaded by `proxmox_download_file` with provider checksum verification
  (`verify = true`, `overwrite = false`).
- Seed: `tools/make-cloud-init-seed.py` renders `cloud-init/user-data` with the public key
  from `inventory/agent-dev.pub`, builds an ISO with project-local `pycdlib`, volume ID
  `CIDATA`, and verifies volume ID, Joliet/Rock Ridge names and file contents by
  reopening it.
- Attachment: `proxmox_virtual_environment_file` uploads the ISO over the API; the VM
  attaches it as `ide3`. There is no `initialization {}` block, no Proxmox snippets
  datastore and no provider SSH connection.
- Bootstrap contents: `agent` user with passwordless sudo, key-only SSH, `python3`,
  `sudo`, `qemu-guest-agent`, and a MAC-matched static `192.168.1.211/24` configuration.
- Readiness: provider `wait_for_ip` is disabled (`disabled = true`; CIDRs cannot be set
  with it). `tools/provision-agent-dev.sh` waits for SSH, runs `cloud-init status --wait`
  and `cloud-init schema`, asserts `qemu-guest-agent`, then invokes Ansible. One apply,
  then readiness — not two provider phases.
- `replace_triggered_by` ties whole-VM replacement to a changed image download, so an
  image swap cannot become a silent in-place disk replacement. The seed is not a
  replacement trigger because Ansible owns post-boot state.

## Controller toolchain

- `ansible/uv.lock`: `ansible-core` `2.21.6`, `pycdlib` `1.22.0`; dev pins include
  `ansible-lint` `26.11.1`, `yamllint` `1.38.0`, `shellcheck-py` `0.11.0.1`.
- `community.sops` `2.5.1`, installed into `.tools/ansible/collections`.
- Project-local SOPS `3.13.3`, SHA256-pinned and installed into `.tools/bin`.
- Terraform CLI `1.17.2`; provider `bpg/proxmox` `0.123.1`.
- All controller artifacts live under Git-ignored `.tools/` and `build/`. No system
  package manager, `sudo` or curl-to-shell pipe is used.

## Guest baseline

1. Debian 13 (trixie) from the pinned image; package archive pinned to
   snapshot.debian.org timestamp `20261124T000000Z` through a deb822 sources template.
2. UEFI (`bios = ovmf`, `machine = q35`), Secure Boot keys not pre-enrolled.
3. Static `192.168.1.211/24` on `vmbr0`, gateway `192.168.1.1`, DNS `1.1.1.1`, MAC
   `02:ad:de:00:00:64`.
4. Non-root `agent` user with sudo and the committed SSH public key; OpenSSH key-only.
5. QEMU guest agent enabled.
6. XFCE on X11 with LightDM autologin of `agent`, `xdotool`, `maim`, `xclip`,
   `firefox-esr`; no KDE, VNC or RDP.
7. OpenCode `2.4.1` and T3 `0.1.12` installed from pinned artifacts with hash checks.
8. Deletion protection from Proxmox and Terraform.

Resources: 8 vCPU, 12 GiB RAM, 200 GiB thin disk on `local-lvm`.

T3 runs as `t3code.service` under `agent`, `T3CODE_HOME=/home/agent/.t3`, bound to
`--host 127.0.0.1 --port 3773`, with `OPENCODE_CONFIG=/etc/opencode/opencode.json` and a
managed `/etc/t3code/policy.json`. OpenCode's config selects provider `neuralwatt`, model
`mimo-v2.6-pro`, and reads its key through `{file:/home/agent/.config/opencode/neuralwatt.key}`.

## Secrets

One tracked SOPS ciphertext and one shared age identity:

- `secrets/secrets.json`: flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY`.
- `secrets/private/age-key.txt`: the single private age identity, mode 0600, Git-ignored.
- `.sops.yaml`: one public age recipient.

Editing after `tools/bootstrap-tools.sh`:

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt .tools/bin/sops edit secrets/secrets.json
```

Decryption happens only on the controller. `tools/with-secrets.sh` runs Terraform commands
with the decrypted values in the process environment. Ansible uses the `community.sops`
lookup plus `from_json` and delivers exactly one value: `NEURALWATT_API_KEY`, written over
SSH to `/home/agent/.config/opencode/neuralwatt.key` (owner `agent`, mode 0600, no trailing
newline, `no_log`). The age key, full JSON and Proxmox credentials never reach the guest.
Terraform sensitive values would still be plaintext in local state, so provider
credentials stay in the process environment.

`secrets/private/` also holds the active SSH private key `agent-dev_ed25519` (mode 0600);
its public key is committed in `inventory/agent-dev.pub`. The deprecated
`secrets/private/legacy/` directory was deleted after verification. The user backs up
`secrets/private/` separately; it is the only recovery root and is not in Git.

## Decisions

### D1 — Only `agent-dev` is specified

`agent-dev` (VMID 100) is the only VM with an OS and configuration decision. Every other
VM's distribution is deferred and must not be assumed by automation.

### D2 — Ownership split: Terraform for Proxmox, cloud-init for bootstrap, Ansible for the guest

Terraform owns Proxmox resources. The NoCloud seed owns only first-boot bootstrap. Ansible
owns packages, configuration files, users and enabled/running services after bootstrap.
Provider-driven initialization and provider SSH are deliberately not used.

### D3 — Debian 13 is the target guest OS

Debian 13 genericcloud plus Ansible is the selected route. The earlier NixOS design was
abandoned before deployment after intermittent desktop read/hash failures (evidence
12–19); no NixOS image or runtime was delivered, and Nix is not required by this design.
Other VM distributions remain deferred.

### D4 — Deletion guards remain until an approved replacement plan

Proxmox `protection` (default true) and Terraform `lifecycle { prevent_destroy = true }`
stay in place. Removing or weakening either is an explicit-review operation tied to a
specific replacement plan. `tools/deploy-agent-dev.sh` refuses plans containing deletes or
replacements; a destructive replacement requires a separate reviewed workflow.

### D5 — Secrets: SOPS + age, one shared identity, one encrypted file

Encrypted credentials are committed as SOPS ciphertext. One age identity decrypts
everything, and there is exactly one payload, `secrets/secrets.json`, flat JSON so
controller-side consumers need no format conversion. Only public recipient metadata and
ciphertext are committed. Private material lives in Git-ignored `secrets/private/` and must
be backed up offline.

Accepted tradeoff: whoever holds the identity and the ciphertext can decrypt every
secret, including the Proxmox API token. No per-consumer compartmentalisation remains.
The guest receives only the one runtime credential it needs (D8), never the age key or the
full JSON.

### D6 — Terraform backend stays local for now

Local state and local backend remain. Remote state, external locking and state migration
are deferred and require their own reviewed change.

### D7 — No hardening pass in this change

`required_version`, provider constraints, `ignore_changes`, provider privileges/TLS
settings, CI and scanners stay untouched. `PROXMOX_VE_INSECURE=true` and the broad token
role remain documented exceptions with their own follow-ups.

### D8 — T3 Code server and OpenCode V2 are required default tools

The guest installs T3 Code server and OpenCode V2 by default with non-secret
configuration in Git. T3 uses its OpenCode driver, so OpenCode owns provider
configuration and reads the delivered credential file. Runtime provider authentication is
still unverified.

### D9 — Graphical agent sandbox is a hard requirement (XFCE on X11)

`agent-dev` must let the agent build applications and drive/test GUIs over SSH:
launch apps, synthesize input and capture screenshots. This is mandatory runtime
acceptance, not an optional extra.

Selected: a standard lightweight XFCE desktop on X11 with LightDM autologin of `agent`,
plus `xdotool`, `maim`, `xclip` and `firefox-esr`. No KDE/Plasma, VNC or RDP. Any
remote-access path must remain loopback-only or SSH-tunnelled. Static configuration
exists; no session, input effect or screenshot has been observed.

## Acceptance gates

### Before any apply

- `tools/terraform init -input=false -lockfile=readonly`, `fmt -check -diff` and
  `validate` pass.
- The plan shows only intended resources, contains no deletes or replacements, and never
  prints the API token, the SSH private key or a secret value.
- The image SHA512, seed SHA256 and artifact hashes are recorded.
- The user reviews the plan and confirms `192.168.1.211`.

### After an approved apply

- The VM exists with approved resources, deletion protection enabled, and a follow-up
  plan reports no drift.
- The guest boots Debian 13; OpenSSH and `qemu-guest-agent` are active; Proxmox reports
  the expected address.
- `agent` has sudo, working DNS and outbound HTTPS.
- Ansible converges, and a second run reports `changed=0`.
- No plaintext secret exists in Terraform state, cloud-init, logs, or anywhere in the
  guest except the one 0600 credential file.

### Runtime acceptance

Every checkbox in `README.md` "Acceptance checklist" must pass on a real guest: cloud-init
status/schema, guest agent, Ansible idempotency, XFCE session, observed input and non-blank
screenshot, T3 loopback/policy, an OpenCode provider-authenticated minimal request, zero
failed services, and then an explicit destroy/rebuild drill with the same checks. Static
checks alone are never sufficient.

## Operational boundary

The agent may inspect and plan autonomously. Initial applies, replacement, destruction,
host power/networking, authentication/permissions, deletion protection and state
migration require user review. A plan is not an apply; no apply has occurred.
