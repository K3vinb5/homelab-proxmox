# NixOS `agent-dev` provisioning and secrets design

Status: **research concluded, written design record — nothing proposed here is
implemented.** The live guest is still the transitional Debian VM applied on
2026-11-25. This document exists so the next change implements a reviewed design
instead of re-deriving one. `SPEC.md` holds the intended target, `STATUS.md` the
executed state, `README.md` the ordered procedure.

Scope of this document: how `agent-dev` (VMID 100) gets a NixOS image, who owns
which layer, which tools ship by default, and how secrets reach each consumer. It
is not an implementation guide and contains no commands to apply.

## Implementation status at a glance

| Area | Currently applied / verified | This design |
| --- | --- | --- |
| Guest OS | Debian 13.8 from a pinned genericcloud qcow2 | NixOS from a self-built, pinned qcow2 — **proposed** |
| Image source | `proxmox_download_file` from cloud.debian.org | Local artifact upload via `proxmox_virtual_environment_file` — **proposed** |
| Guest configuration | cloud-init seed + one manual `apt-get install qemu-guest-agent` | NixOS flake in Git owns users, SSH, network, packages, services — **proposed** |
| Terraform VM resource | `proxmox_virtual_environment_vm`, ovmf/q35, guards on | Same resource; Debian download and `initialization {}` removed — **proposed** |
| Secrets source | `~/.config/proxmox/terraform.env` (0600) only | SOPS + age encrypted in Git for every consumer — **proposed** |
| Default tools | None of them | OpenCode V2 + T3 Code server — **proposed, package availability unverified** |
| Deletion guards | `protection = true`, `prevent_destroy = true` | Unchanged until an approved replacement plan |

## 1. Provisioning: prebuilt NixOS image, imported by Terraform

**Selected:** build the guest image from the `agent-dev` NixOS flake, upload it,
import it.

- The flake pins one exact nixpkgs revision and builds an EFI-bootable qcow2
  (`qemu-efi` variant) through the NixOS image modules
  ([`nixos/modules/image/images.nix`](https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/image/images.nix),
  [`nixos-rebuild build-image`](https://nixos.org/manual/nixos/stable/#sec-image-nixos-rebuild-build-image)).
  The exact attribute/variant name must be confirmed against the pinned revision
  at implementation; it is not asserted here.
- The built artifact is checksummed and uploaded from a local path with
  `proxmox_virtual_environment_file` (checksum fields, `import` content on `local`)
  ([provider file docs](https://github.com/bpg/terraform-provider-proxmox/blob/v0.123.1/docs/resources/virtual_environment_file.md)),
  then referenced by `disk.import_from` on the existing VM
  ([provider VM docs](https://github.com/bpg/terraform-provider-proxmox/blob/v0.123.1/docs/resources/virtual_environment_vm.md)).
- `proxmox_download_file` disappears from the target: a custom-built image has no
  upstream URL to pin, and the transfer is still checksum-verified at upload.
- The `initialization {}` block disappears. There is **no cloud-init** in the
  target and no two-phase Debian workaround.

Ownership after the change:

| Owner | Responsibility |
| --- | --- |
| Terraform | VM hardware, `bios = ovmf`, `machine = q35`, SCSI hardware, EFI disk (`pre_enrolled_keys = false`), CPU/RAM/200 GiB disk, fixed-MAC NIC, `protection`, `prevent_destroy`, image artifact |
| NixOS (Git) | Users, SSH keys and `sshd`, MAC-matched static `192.168.1.211/24` + gateway + DNS, packages, services, `qemu-guest-agent` |

Because `qemu-guest-agent` is declared in the image, the provider's
`wait_for_ip` becomes valid from first boot and the transitional phase-1/phase-2
split is gone.

**Rejected:** `nixos-anywhere` + Disko for this VM. It needs install media or a
kexec/SSH bootstrap session and a running throwaway system before the real one
exists — more moving parts, and Terraform would have to orchestrate a remote
interactive install. Importing a prebuilt image keeps the create path a single
disk import.

**Unverified, must be proven by plan/runtime before cutover:** first boot of this
image on this exact Proxmox VE 9.2.41 / OVMF stack; guest-agent address report
timing; provider behaviour when `import_from` changes on an existing disk (a
replacement is expected and intended — it must show up as such in the plan, not
as silent drift).

Image pinning rule: exact nixpkgs revision plus the artifact's sha256 get recorded
in `README.md` "Pinned versions" at implementation. No `latest`, no unpinned URL.

## 2. Guest tooling defaults: OpenCode V2 and T3 Code

- Both are hard defaults of the guest configuration, not optional extras, per
  `SPEC.md` D8.
- **Before pinning nixpkgs, verify** that the chosen revision actually packages
  OpenCode V2 and T3 Code (attribute names, versions). That is not verified today
  and must not be assumed.
- T3 runs headless via `t3 serve`, its supported server entrypoint
  ([T3 user docs](https://github.com/pingdotgg/t3code/tree/main/docs/user)). Unit
  name, port, flags and environment come from those docs at implementation — no
  invented fields.
- T3 uses its **OpenCode driver**, so OpenCode owns LLM provider credentials and T3
  needs no duplicate Claude/Codex logins. OpenCode's own configuration is therefore
  the single auth point ([config](https://opencode.ai/docs/config),
  [providers](https://opencode.ai/docs/cli/providers)).
- Split: non-secret provider/model/policy/feature-flag configuration is plaintext
  in Git; credentials are SOPS-encrypted values (section 3). T3 policy is
  readable configuration and must never contain a secret.
- **Deliberately unspecified here:** exact service exposure (loopback vs LAN), T3
  and OpenCode client authentication, and migration of the current desktop
  settings. These get specified during implementation from supported docs plus the
  sanitized current configuration — not guessed in a design record.

## 3. Secrets source: SOPS + age

**Selected:** SOPS with age as the one encrypted-Git secrets source for all
consumers ([SOPS age identities](https://getsops.io/docs/usage/identities/age/)).

- Public age recipients for each consumer context live in `.sops.yaml` in Git.
- One private age identity per consumer context, held **outside** Git, plus an
  operator identity/recovery copy.
- Encrypted credentials (tokens, private keys, passwords) are committed as
  SOPS-encrypted values; plaintext non-secret provider settings stay in Git.
- Invariant: no plaintext secret in the Nix store, in cloud-init (the target has
  none), in Terraform state or plans, or in logs.

**Rejected:** `git-crypt`. It decrypts whole files transparently in the working
tree, offers no per-recipient model for several consumers, and has no
activation-time delivery — it pushes plaintext toward the Nix store and the
working tree instead of a runtime-only path.

## 4. Delivery per consumer

| Consumer | Selected mechanism | Today |
| --- | --- | --- |
| Terraform CLI / Proxmox provider | `sops exec-env` injects decrypted values into the process environment ([SOPS advanced usage](https://getsops.io/docs/usage/advanced/)); provider auth stays environment-only, so the token never becomes HCL or state input | transitional: `~/.config/proxmox/terraform.env` (0600) |
| NixOS guest | `sops-nix` decrypts at activation into root-controlled `/run/secrets`, outside the Nix store ([sops-nix](https://github.com/Mic92/sops-nix)) | none |
| Standalone container VMs (future) | Root-only runtime secret files written from decrypted values, or Compose `secrets:` / Podman secrets ([Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/)) | no container VM exists |
| Kubernetes (only if later selected) | Supported GitOps SOPS decryption, e.g. Flux `decryption` with SOPS/age ([Flux SOPS](https://fluxcd.io/flux/guides/mozilla-sops/)) | not adopted, not planned now |

No Flux or other distribution tooling is adopted by this design. Kubernetes is
listed only so the secrets source is not designed into a corner if it is ever
chosen.

## 5. Age-key bootstrap to a new guest

This is **automation, not a manual per-rebuild step**, and it is the piece that
makes a zero-touch rebuild claim honest.

1. The pinned image boots with SSH, the `agent` user and no secrets inside it.
2. A delivery script pushes the guest's dedicated age identity over an SSH
   session's stdin (write to a root-owned, 0600 path such as
   `/var/lib/sops-nix/key.txt`) — scripted, never echoed, never a copy-paste
   operator step.
3. Code-driven `nixos-rebuild switch` / service activation then runs, which
   decrypts from that key and produces provider-ready services.

Forbidden destinations for the key or any secret value: Terraform resources or
state, cloud-init, the Nix store, process arguments, logs, plaintext Git.

Genuinely external inputs that stay human-held: the initial secret values and the
operator recovery key. Their origin, storage, use order and recovery procedure are
documented in `README.md`; their values are never committed.

**Honest limit:** a provider OAuth flow that requires a human browser cannot meet a
zero-touch rebuild. Either the provider supports API-key/environment auth (prefer
that, and prefer API-key/env providers through OpenCode) or the credential needs a
separately approved persistent/restored store. Neither is demonstrated yet.

## 6. Terraform secrets caveat

`sensitive = true` only redacts CLI output; a sensitive resource argument is still
plaintext in state and in plan files
([Terraform sensitive data](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)).
Consequences held by this design:

- Proxmox provider credentials come from the environment, never from variables
  that land in resources or state.
- Guest secrets must not be passed as Terraform resource arguments.
- Local state stays mode 0600 and Git-ignored. Remote backend/locking is deferred
  (`SPEC.md` D6); changing it would need its own reviewed change.

## 7. Data replacement

Replacing the VM destroys disk-resident OpenCode sessions and mutable T3/OpenCode
state. For this approved disposable agent VM that loss is accepted (`SPEC.md` D3),
and sessions are treated as disposable. A persistent data disk or backup/restore
path is a separate later decision and is not silently added by this design.

## 8. Verification gates before this is called done

Static: `nix flake check` and the image build succeed; artifact format and sha256
recorded; `terraform -chdir=terraform fmt -check -diff`, `validate`, and
`plan -detailed-exitcode` succeed with the replacement diff explicitly reviewed.

Runtime: UEFI boot; MAC-matched `192.168.1.211/24`; SSH login as `agent` with the
dedicated key; `qemu-guest-agent` visible to the Proxmox API; scripted age-key
injection completed with no secret in plan, state or logs.

Services: T3 `serve` and OpenCode active, plus one provider-authenticated live
check. Convergence: a second identical run changes nothing.

Final proof: one approved destroy + rebuild of `agent-dev` from Git reaching the
same state with no manual configuration beyond external secret availability. Every
destructive plan is inspected first and limited to VMID 100 and its resources. No
Debian fallback and no preservation of the current guest.

## 9. Open claims — do not restate as verified facts

- First boot of the image on this PVE/OVMF, and `import_from`-change/replacement
  semantics.
- Exact provider checksum behaviour for a local `source_file` upload at
  `bpg/proxmox` 0.123.1 — confirm the supported fields before relying on them.
- Presence, attribute names and versions of OpenCode V2 and T3 Code in the pinned
  nixpkgs revision.
- Exact T3/OpenCode service units, ports, exposure and client authentication;
  migration of current desktop settings.
- `sops-nix` activation specifics on this image; end-to-end scripted key delivery.
- Per-provider OAuth versus API-key/environment readiness.
- Zero-touch rebuild: not yet demonstrated.
