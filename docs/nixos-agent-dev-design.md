# NixOS `agent-dev` provisioning and secrets design

Status: **design record, now backed by committed WIP source on branch
`nixos-agent-dev-wip`; nothing is applied.** The flake, guest modules, SOPS
ciphertext, scripts and Terraform wiring are committed and pushed on that branch and
pass source review, but an unresolved local storage read fault (intermittent wrong
bytes on full-file reads) blocks the image artifact, so no valid target-side artifact
exists and nothing has booted. A graphical desktop session for the agent is a
**mandatory, currently unimplemented** requirement: the selected direction is a
standard lightweight **XFCE on X11** desktop
(§2a), and no GUI runtime evidence exists. Secrets remain the current two-file
implementation; the one-shared-identity, single-`secrets/secrets.json` target (§3) is
specified but **not migrated**.
`SPEC.md` holds the intended target, `STATUS.md` the executed state, `README.md` the
ordered procedure. This document still exists so the next change implements a
reviewed design instead of re-deriving one.

Scope of this document: how `agent-dev` (VMID 100) gets a NixOS image, who owns
which layer, which tools ship by default, how the agent gets a usable graphical
session, and how secrets reach each consumer. It is not an implementation guide and
contains no commands to apply.

## Implementation status (committed WIP on `nixos-agent-dev-wip`, unapplied)

- **Source PASS**: an independent reviewer passed the NixOS, secrets and tools
  scope after corrections. `nix fmt --check`, `nix flake check`, `bash -n`,
  `shellcheck`, SOPS `filestatus` and `git diff --check` pass; the T3 managed-policy
  check passed; the pinned OpenCode 2.3.0 accepts the generated config and reports
  model id `neuralwatt/mimo-v2.6-pro`.
- **Build BLOCKED**: full-file reads on the build host intermittently return content
  that does not match its registered NAR hash; the previous qcow2 is quarantined and
  the corrected clean build failed on `hwdb.bin`. The evidence-15 recheck found the
  store paths now match their registration, so the content is intact and the fault is
  at the read layer, still unexplained. Read-only host diagnostics are complete
  (evidence 12–15): SMART and kernel logs show no failing-NVMe evidence, but RAM/IMC/
  PCIe faults and unlogged ext4 damage are not excluded, so no build should be
  attempted yet (`STATUS.md`).
- **Runtime UNAPPLIED**: no Proxmox or guest change, no boot, no T3/OpenCode
  service. The live VM is still Debian.
- **Cutover**: the three-apply A/B/C sequence is in `README.md`; none of it has been
  executed. A normal apply is forbidden for the initial cutover.

## Implementation status at a glance

| Area | Currently applied / verified | This design |
| --- | --- | --- |
| Guest OS | Debian 13.8 from a pinned genericcloud qcow2 | NixOS from a self-built, pinned qcow2 — **WIP source committed, image blocked** |
| Image source | `proxmox_download_file` from cloud.debian.org | Local artifact upload via `proxmox_virtual_environment_file` — **HCL is committed WIP, no artifact** |
| Guest configuration | cloud-init seed + one manual `apt-get install qemu-guest-agent` | NixOS flake in Git owns users, SSH, network, packages, services — **modules are committed WIP, never built** |
| Terraform VM resource | `proxmox_virtual_environment_vm`, ovmf/q35, guards on | Same resource; Debian download and `initialization {}` removed — **HCL is committed WIP, never applied** |
| Secrets source | `~/.config/proxmox/terraform.env` (0600) only | SOPS + age encrypted in Git: **one shared identity**, one flat `secrets/secrets.json`, private material in-repo under `secrets/private/` — **specified, not migrated** |
| Default tools | None of them | OpenCode V2 (2.3.0) + T3 Code server (0.1.8) — **configured in source, never started** |
| Agent GUI session | None | **XFCE on X11** desktop with session bus and screenshot/input tooling — **mandatory design, unimplemented** (§2a) |
| Deletion guards | `protection = true`, `prevent_destroy = true` | Unchanged until the reviewed A/B/C cutover |

## 1. Provisioning: prebuilt NixOS image, imported by Terraform

**Selected:** build the guest image from the `agent-dev` NixOS flake, upload it,
import it.

- The flake pins one exact nixpkgs revision and builds an EFI-bootable qcow2
  (`qemu-efi` variant) through the NixOS image modules
  ([`nixos/modules/image/images.nix`](https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/image/images.nix),
  [`nixos-rebuild build-image`](https://nixos.org/manual/nixos/stable/#sec-image-nixos-rebuild-build-image)).
  The committed WIP implementation uses
  `nixosConfigurations.agent-dev-image.config.system.build.images.qemu-efi`; the
  build itself is blocked by host storage read faults, not by source selection.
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

**Verified in plan, not runtime:** bpg 0.123.1 plans an `import_from` change as an
in-place disk swap rather than a replacement; `replace_triggered_by` does not fire
for a first-time create of the image resource, so the initial cutover needs an
explicit `-replace`. Later image changes do trigger whole-VM replacement once the
image resource is in state. **Still unverified:** first boot on this exact Proxmox
VE 9.2.41 / OVMF stack, and guest-agent address-report timing.

Image pinning rule: the exact nixpkgs revision is pinned in `flake.lock` and
recorded in `README.md` "Pinned versions", but the artifact sha256 cannot be recorded
until a build passes the integrity gates. No `latest`, no unpinned URL, and no
quarantined artifact may be promoted.

## 2. Guest tooling defaults: OpenCode V2 and T3 Code

- Both are hard defaults of the guest configuration, not optional extras, per
  `SPEC.md` D8.
- Package presence is now verified in the pinned revision: OpenCode 2.3.0 and T3
  Code 0.1.8 exist as packages. That is static package evidence, not service
  verification.
- T3 runs headless via `t3 serve`, its supported server entrypoint
  ([T3 user docs](https://github.com/pingdotgg/t3code/tree/main/docs/user)). The
  committed unit, flags and environment on `nixos-agent-dev-wip` are taken from the
  pinned package's CLI; they have not been run.
- T3 uses its **OpenCode driver**, so OpenCode owns LLM provider credentials and T3
  needs no duplicate Claude/Codex logins. OpenCode's own configuration is therefore
  the single auth point ([config](https://opencode.ai/docs/config),
  [providers](https://opencode.ai/docs/cli/providers)).
- Split: non-secret provider/model/policy/feature-flag configuration is plaintext
  in Git; credentials are SOPS-encrypted values (section 3). T3 policy is
  readable configuration and must never contain a secret.
- **Specified in committed WIP source, not runtime-verified:** loopback-only
  `t3 serve` on `127.0.0.1:3773`, a managed policy at `/etc/t3code/policy.json`,
  OpenCode's `/etc/opencode/opencode.json`, and a one-time desktop
  `Add Environment -> SSH` pairing. Client authentication beyond loopback/SSH and
  migration of the current desktop settings remain open.

## 2a. Graphical agent sandbox — mandatory, XFCE on X11

**Requirement:** `agent-dev` is a *graphical* sandbox. The agent must be able to
build applications and drive/test their GUIs itself over SSH — launch a GUI
application, synthesize clicks and keystrokes, observe the result, and capture
screenshots. This is a hard acceptance requirement of the target guest, not an
optional later extra, and the system is not complete without runtime evidence of
it. The user granted autonomy on the stack and asked for the lightest suitable
option.

**Selected:** a standard lightweight **XFCE desktop on X11**, not a hand-assembled
virtual X server.

| Piece | Role |
| --- | --- |
| XFCE session on X11 | The desktop the agent operates: window manager, panel, and normal X11 clients |
| Session bus (`dbus`) | Standard per-session message bus so desktop components and apps that require it behave normally |
| Screenshot tool | Standard capture of the screen or a window into an artifact file |
| Input automation | Standard X11 input tooling to launch/focus windows, click, type and send key events |
| Remote access (optional) | Only over SSH or a loopback-bound service behind a tunnel; a LAN-exposed remote desktop listener is rejected |

Why XFCE: a conventional desktop gives a predictable window manager, a real session
bus and standard tooling, which lowers agent confusion and application-compatibility
risk compared with assembling a bare X server plus window manager by hand, while
staying much lighter than KDE/Plasma. **No KDE/Plasma.**

**Replaces and rejects:** the previous Xvfb + Openbox + optional `x11vnc` direction,
and RDP. Xvfb provides no normal desktop session and Openbox leaves session and
application behaviour to be hand-wired — the confusion this decision removes.

**Scope discipline:** include only the desktop, its session bus and a small initial
set of GUI test tools. Browsers and language/framework runtimes are added *as needed*
through the NixOS configuration, never by ad-hoc installs inside the running guest.

**Implementation caveat:** exact NixOS display-manager, autologin/console, session
and any remote-access wiring — and the concrete screenshot/input package names — must
be verified against the pinned nixpkgs revision during implementation. This section
records the selected direction only; no option names are asserted here, nothing is
implemented, and no session exists today.

## 3. Secrets source: SOPS + age, one shared identity, one encrypted file

**Selected:** SOPS with age as the one encrypted-Git secrets source for all
consumers ([SOPS age identities](https://getsops.io/docs/usage/identities/age/)).

- **One shared age identity** decrypts everything, and there is exactly one encrypted
  payload: tracked `secrets/secrets.json`. It is deliberately **flat JSON**, so
  `sops exec-env` can inject Terraform provider variables and `sops-nix` can consume
  guest keys from the same file without conversion.
- It holds all homelab provider credentials — initially Proxmox and Neuralwatt — and
  later credentials are added there. Plaintext non-secret provider settings stay in
  Git.
- Only the **public** age recipient and the ciphertext are committed.
- All local private/plaintext inputs live inside this repository under
  `secrets/private/`, which must be Git-ignored — especially
  `secrets/private/age-key.txt` — rather than in unrelated home-directory paths.
  Creating that directory requires a `git check-ignore` proof.
- Invariant: no plaintext secret in the Nix store, in cloud-init (the target has
  none), in Terraform state or plans, or in logs.

Security tradeoff, stated plainly: one key plus the ciphertext unlocks every secret,
including the Proxmox API token, so anyone who obtains the VM's key gets all of it.
No per-consumer isolation remains. The user accepted that cost for simplicity and
will back up the ignored private material separately.

Target operator commands, once the migration exists:

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit secrets/secrets.json
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops decrypt secrets/secrets.json
```

`sops decrypt` writes plaintext to the terminal — never log, paste or commit it.

Current implementation, unchanged: `.sops.yaml` holds two public recipients (operator
and `agent-dev`), ciphertext lives in `secrets/terraform.env` and
`secrets/agent-dev.yaml`, both passing `sops filestatus`, and the private identities
are external (`~/.config/sops/age/keys.txt`,
`~/.config/homelab-proxmox/age/agent-dev.txt`). **No migration has happened**: neither
`secrets/secrets.json` nor `secrets/private/` exists, the latter is not yet covered by
an ignore rule, and the move needs a trusted SOPS binary plus a reviewed change.

**Rejected:** `git-crypt`. It decrypts whole files transparently in the working
tree, offers no per-recipient model for several consumers, and has no
activation-time delivery — it pushes plaintext toward the Nix store and the
checkout instead of a runtime-only path.

## 4. Delivery per consumer

| Consumer | Selected mechanism | Today |
| --- | --- | --- |
| Terraform CLI / Proxmox provider | `sops exec-env` on `secrets/secrets.json` injects decrypted values into the process environment ([SOPS advanced usage](https://getsops.io/docs/usage/advanced/)); provider auth stays environment-only, so the token never becomes HCL or state input | **Current:** ciphertext `secrets/terraform.env`; the shell still sources `~/.config/proxmox/terraform.env` (0600). `secrets/secrets.json` does not exist yet |
| NixOS guest | `sops-nix` decrypts the same `secrets/secrets.json` at activation into root-controlled `/run/secrets`, outside the Nix store ([sops-nix](https://github.com/Mic92/sops-nix)); the identity is the shared one | **Current:** ciphertext `secrets/agent-dev.yaml`; no identity deployed, `sops-nix` never activated |
| Standalone container VMs (future) | Root-only runtime secret files written from decrypted values, or Compose `secrets:` / Podman secrets ([Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/)) | no container VM exists |
| Kubernetes (only if later selected) | Supported GitOps SOPS decryption, e.g. Flux `decryption` with SOPS/age ([Flux SOPS](https://fluxcd.io/flux/guides/mozilla-sops/)) | not adopted, not planned now |

No Flux or other distribution tooling is adopted by this design. Kubernetes is
listed only so the secrets source is not designed into a corner if it is ever
chosen.

## 5. Shared age-key bootstrap to a new guest

This is **automation, not a manual per-rebuild step**, and it is the piece that
makes a zero-touch rebuild claim honest.

1. The pinned image boots with SSH, the `agent` user and no secrets inside it.
2. A delivery script pushes the **shared** age identity — the same one held locally at
   `secrets/private/age-key.txt` — over an SSH session's stdin into a root-owned, 0600
   path such as `/var/lib/sops-nix/key.txt`. Scripted, never echoed, never a
   copy-paste operator step.
3. Code-driven `nixos-rebuild switch` / service activation then runs, which decrypts
   `secrets/secrets.json` with that key and produces provider-ready services.

Accepted consequence of one shared identity: the guest key unlocks **every** secret in
`secrets/secrets.json`, including the Proxmox credentials, so a compromised sandbox VM
exposes the whole homelab credential set. A guest rebuild gets no narrower key;
rotating means re-encrypting the single file for the new public recipient.

Forbidden destinations for the key or any secret value: Terraform resources or
state, cloud-init, the Nix store, process arguments, logs, plaintext Git.

`tools/bootstrap-agent-dev.sh` implements steps 2–3: it waits for SSH, streams the
identity into `/var/lib/sops-nix/key.txt` (root 0600), then runs
`nixos-rebuild switch --flake .#agent-dev --target-host agent@192.168.1.211
--elevate sudo`. It has **never been executed against a guest**. Host keys are TOFU
(`accept-new`), so a rebuilt VM needs `--replace-host-key`. T3 also needs one manual
desktop `Add Environment -> SSH` pairing; later rebuilds pair automatically over
SSH.

Genuinely external inputs that stay human-held: the initial secret values and the
shared private age identity. Their origin, storage, use order and recovery procedure
are documented in `README.md`; their values are never committed.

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

Static/source (currently passing): `nix fmt --check`, `nix flake check`, `bash -n`,
`shellcheck`, SOPS `filestatus`, reviewer PASS, T3 `policy check`, and the pinned
OpenCode config acceptance. `terraform fmt -check -diff` and `validate` also pass.

Artifact (currently blocked): the image build succeeds with registered NAR hash ==
computed hash, two equal SHA256 reads, and a clean `qemu-img check`; the artifact
sha256 is then recorded. No plan from the quarantined artifact is valid.

Plan: `plan -detailed-exitcode` succeeds with the replacement diff explicitly
reviewed. The initial cutover follows the reviewed three-apply A/B/C sequence (a
normal apply is forbidden); step C ends with a no-change plan.

Runtime: UEFI boot; MAC-matched `192.168.1.211/24`; SSH login as `agent` with the
dedicated key; `qemu-guest-agent` visible to the Proxmox API; scripted age-key
injection completed with no secret in plan, state or logs.

GUI (mandatory, no evidence today): the XFCE on X11 session is active as `agent`
with its session bus; a simple GUI application launches on it; a harmless synthesized
input (e.g. a click or keystroke) produces an observable effect; a screenshot artifact
is captured and is non-blank; any remote-access path is loopback-only or
SSH-tunnelled; and both a session/service restart and an idempotent Nix redeploy
retain the declared GUI configuration.

Services: T3 `serve` and OpenCode active, plus one provider-authenticated live
check. Convergence: a second identical run changes nothing.

Final proof: one approved destroy + rebuild of `agent-dev` from Git reaching the
same state with no manual configuration beyond external secret availability,
including GUI test evidence from §2a/§8. Every
destructive plan is inspected first and limited to VMID 100 and its resources. No
Debian fallback and no preservation of the current guest.

## 9. Open claims — do not restate as verified facts

- First boot of the image on this PVE/OVMF, guest-agent timing, and actual runtime
  replacement.
- `disk.import_from` is planned as an in-place swap, and a first-time image create
  does not trigger `replace_triggered_by`; both are plan-verified, but an actual
  replacement has not run.
- Provider checksum behaviour for a local `source_file` upload at `bpg/proxmox`
  0.123.1: the HCL validates, but no upload has executed.
- Actual `sops-nix` activation on this image; end-to-end scripted key delivery.
- T3/OpenCode service start, client authentication beyond loopback/SSH, and
  migration of current desktop settings.
- Graphical sandbox: XFCE on X11 session and session bus, screenshot/input tooling,
  display-manager/autologin and remote-access wiring, screenshot quality, and
  persistence across restart/redeploy — all unimplemented, no runtime evidence
  exists. Xvfb + Openbox + `x11vnc` are rejected options.
- Secrets consolidation: `secrets/secrets.json` does not exist, no one-shared-identity
  migration has run, `secrets/private/` is not created yet (its ignore rule exists as
  of `ad8ae74`), and `sops-nix` consuming a flat JSON file is unverified.
- Per-provider OAuth versus API-key/environment readiness.
- Zero-touch rebuild: not yet demonstrated.
- Host storage integrity: the local Nix store mismatch is unresolved. Read-only
  diagnosis found no failing-NVMe evidence (healthy SMART, root ext4 zero errors,
  no NVMe or MCE/EDAC kernel errors this boot) but cannot exclude silent
  corruption, RAM/IMC faults or unlogged ext4 damage. Next choices are Memtest86+ or
  a comparison build on another trusted machine. The separate `sda1`
  `errors_count=3` `e2fsck` recommendation needs its own offline review.
