# Proxmox Infrastructure Specification

Status: this file specifies the **intended target**. Only a transitional Debian
VM is applied today — see "Target versus current implementation". The NixOS
implementation is **source-complete work in progress on branch `nixos-agent-dev-wip`**:
the flake pins, guest modules (base, OpenCode, T3, shared XFCE desktop), the
consolidated SOPS ciphertext and the tooling pass source review and static checks, and
the final image build (evidence 18) **failed before its integrity gates and
publication**, so the implementation changes are not
yet committed as an implementation commit, no artifact exists and nothing target-side
has booted. An unresolved local storage read fault intermittently returns wrong bytes on
full-file reads; it is **not solved**. The user-approved single repair (evidence 19) fixed
the `icu4c-78.3` path but the one retry failed on a different path with three differing
hashes, so path-by-path repair is not a solution and the realistic next options are
Memtest86+ (reboot approval) or another trusted Linux builder.
The **graphical sandbox** (D9, XFCE on X11) is statically implemented; GUI runtime
evidence is still required and does not exist. The secrets design (D5) is now the
implemented single-file/one-key layout, verified locally in evidence 16.
Executed evidence, verified facts and open gaps are in `STATUS.md`; the ordered
rebuild procedure is in `README.md`.

Terraform configuration lives in `terraform/`; run every Terraform command from
the repository root with `terraform -chdir=terraform ...`.

The selected design for the NixOS guest — image build and import, ownership split,
default tools, secrets source, per-consumer delivery and key bootstrap — is
recorded in `docs/nixos-agent-dev-design.md`. The implementation on
`nixos-agent-dev-wip` follows it; the document remains a design record, not evidence
of an applied state.

## Target versus current implementation

| Area | Intended target (this specification) | Current implementation (applied / source on `nixos-agent-dev-wip`) |
| --- | --- | --- |
| Proxmox resources | Terraform configuration in `terraform/`, local state | Applied 2026-11-25: pinned Debian image + VMID 100 `agent-dev`. NixOS HCL exists in the branch working tree but is not applied |
| Guest operating system | NixOS, declared in Git | Debian 13.8 trixie from a pinned genericcloud qcow2; a NixOS flake is on `nixos-agent-dev-wip`; the image build failed before its gates (evidence 18) |
| Guest packages, files, users, services | NixOS configuration in Git; secrets via SOPS + `sops-nix` | `cloud-init` bootstrap plus one manual `apt-get install qemu-guest-agent` over SSH; NixOS modules (including the XFCE desktop) and the consolidated SOPS ciphertext are in the branch, never built or booted |
| `agent-dev` role | Disposable graphical sandbox: build apps and drive/test their GUIs over SSH through screenshots and input automation (D9) | Live, deletion-protected VM; the GUI sandbox exists only as source (D9) |
| Any other VM | Distribution choice deferred — not specified | None |
| Terraform backend | Local backend for now; remote backend/locking deferred (D6) | Local `terraform/terraform.tfstate` |

No target item is applied or running. The source on `nixos-agent-dev-wip` declares the
target configuration, but it has never produced a verified artifact or booted. `main`
is unchanged at `d7ae471`. The Debian
VM and its two-phase bootstrap exist only to prove the Proxmox layer; they are
historical and will be replaced, not converted in place.

## NixOS implementation status (source on `nixos-agent-dev-wip`, unapplied)

Present in the branch working tree (the implementation itself is **not yet committed**
as an implementation commit) and **not applied to any VM**:

- `flake.nix` / `flake.lock` pin nixpkgs
  `619c39f6eac5d1ed6b8f073a9414baf7034b2356` and sops-nix
  `d5abe5e53200ad48254e8e6bd95e6cef94e66577`, and define both `agent-dev-image`
  (minimal, secret-free first boot) and `agent-dev` (full, sops-nix + T3). Both import
  the shared `nix/modules/desktop.nix`.
- `inventory/agent-dev.json` + `inventory/agent-dev.pub` are the shared non-secret
  guest facts read by both NixOS and Terraform.
- `.sops.yaml` (one public age recipient) and the single tracked ciphertext
  `secrets/secrets.json` — flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY`. The shared
  private identity is Git-ignored at `secrets/private/age-key.txt`; old private
  material is preserved ignored under `secrets/private/legacy/`. Implemented and
  verified locally (D5, evidence 16).
- Guest modules: base system, OpenCode V2 configuration (pinned package 2.3.0,
  model `neuralwatt/mimo-v2.6-pro`), T3 Code headless `t3 serve` bound to
  `127.0.0.1:3773` with a managed policy, and the XFCE desktop (D9).
- `tools/build-agent-dev.sh` (integrity-gated image build) and
  `tools/bootstrap-agent-dev.sh` (SSH-stdin shared age key, then `nixos-rebuild switch`).
- Terraform HCL wired to `build/agent-dev.qcow2`, the inventory, a content-hashed
  `proxmox_virtual_environment_file` upload, no cloud-init, and
  `replace_triggered_by` for later image changes.

Acceptance is deliberately split, and the split is binding:

- **Source/static — PASS**: independent reviewer PASS for the NixOS, secrets and
  tools scope after corrections; `nix fmt --check`, `nix flake check`, `bash -n`,
  `shellcheck`, SOPS `filestatus` on `secrets/secrets.json`, `sops exec-env`,
  `sops-nix` evaluation and `git diff --check` pass; old and new secret values matched
  4 of 4 (evidence 16); both configurations evaluate with XFCE 4.20.4 and Firefox
  160.0.1 (evidence 17); the T3 managed-policy check passed; the pinned OpenCode 2.3.0
  accepts the generated config.
- **Artifact/build — FAILED, keeps failing on new paths**: evidence 18 could not
  import store path `…-icu4c-78.3` (registered/cache narHash
  `sha256-2/DeFO9YSX7Lh5237xc9iSnBrUjANwH81j1O1Lp/5cQ=` vs host read
  `sha256-Ek6piEaIBxgzVAts5YsKtvFvCvArQLeL9SKDyWTKwcE=`, confirmed by host-side
  `nix hash path`), so no artifact gate ran. Evidence 19 then ran the single approved
  `nix store repair -L …-icu4c-78.3`, which succeeded and left that path matching
  `sha256-2/DeFO9YS…`; the one retry failed on
  `…-nixos-26.11.20261122.619c39f` with registered `sha256-rIXnWimZ…`, build read
  `sha256-jHe3Stm…` and an independent third value `sha256-3S+x9U4…`. That shows the
  fault is not one bad cached path and no further repair or retry was run. There is no
  artifact, symlink, sidecar, `qemu-img` result or valid replacement plan; `build/`
  contains only `.build.lock`. The previous artifact stays quarantined (`STATUS.md`,
  evidence 12 and 15), and the storage read fault behind it is unresolved. No hardware
  failure is proven; Memtest86+ (reboot approval) or another trusted builder are the
  realistic next options, neither approved.
- **Target/runtime — UNAPPLIED**: no Proxmox change, no replacement, no boot. The
  live guest is still Debian. This project is **not** fully rebuildable.
- **GUI runtime — MISSING**: the desktop is configured in source but no session,
  application launch, synthesized input or screenshot has been observed.

The reviewed cutover sequence (A/B/C) and its exact checkpoints are in `README.md`;
no step has been executed. A normal `terraform apply` is **forbidden** for the
initial cutover even after a valid artifact exists.

## Verified Proxmox baseline

- One standalone Proxmox VE 9.2.41 node named `pve`, API `https://192.168.1.210:8006/`.
- Intel i5-12450H, 12 logical CPUs, 31.09 GiB RAM, approximately 29.24 GiB free at inventory.
- `local` directory storage: 83.08 GiB available; `local-lvm` LVM-thin: 1754.72 GiB available.
- `vmbr0` is active on `nic0`, address `192.168.1.210/24`, gateway `192.168.1.1`.
- API authentication uses the dedicated `terraform@pve!provider` token. The token is
  read from the tracked SOPS ciphertext `secrets/secrets.json` via
  `sops exec-env secrets/secrets.json 'terraform -chdir=terraform ...'`, never from Git
  plaintext, HCL literals, or a home-directory env file.
- The installed certificate is self-signed; `PROXMOX_VE_INSECURE=true` is a temporary bootstrap exception to be removed after certificate trust is configured.

## Decisions

### D1 — Only `agent-dev` targets NixOS

`agent-dev` (VMID 100) is the only VM with an OS decision. Every other VM's
distribution is deferred and must not be assumed by automation. No additional VM
is specified today.

### D2 — Ownership split: Terraform for Proxmox, NixOS for the guest

Terraform owns Proxmox resources only: VM hardware, disks, NICs, the pinned image
artifact, and deletion protection.

The NixOS configuration owns the guest operating system, packages, configuration
files, users, and enabled/running services. The target has **no cloud-init**: the
guest image creates the `agent` user, its SSH key, SSH access and the MAC-matched
static network configuration itself on first boot. The current Debian guest's
cloud-init seed is transitional and disappears with the replacement (D3); see
`docs/nixos-agent-dev-design.md` §1.

### D3 — The Debian VM is disposable and will not be preserved

The current Debian guest, its two-phase bootstrap, and the manual
`qemu-guest-agent` install are transitional/historical. Debian is not a
supported target for `agent-dev` and will not be preserved or upgraded into the
target: the guest is replaced, not migrated in place. The user treats
`agent-dev` as disposable for testing, replacement, and eventual deletion.

Even so, both deletion guards stay in place (D4) until a replacement plan has
been separately inspected and approved. A three-apply cutover sequence with
reviewed checkpoints is documented in `README.md`; none of it has been executed,
and this change performs no apply, destroy, or replacement.

### D4 — Deletion guards remain until an approved replacement plan

Proxmox `protection = true` and Terraform `lifecycle { prevent_destroy = true }`
stay exactly as they are. Removing or weakening either one is an explicit-review
operation tied to a specific replacement plan, never a side effect of a guest OS
change. The initial cutover therefore uses the reviewed A/B/C sequence in
`README.md`: protection is lowered only on a dedicated cutover commit, the
replacement is applied only from an inspected saved `-replace` plan, and the
guards are restored before the final no-change plan.

### D5 — Secrets design: SOPS + age, one shared identity, one encrypted file

(Implemented locally; evidence 16. `sops filestatus`, `sops exec-env` and `sops-nix`
evaluation pass, and the pre-migration values matched 4 of 4.)

Chosen over `git-crypt`, which decrypts whole files transparently — pushing plaintext
toward the Nix store and the checkout — and has no activation-time delivery:

- Encrypted credentials (tokens, private keys, passwords) are committed to Git as
  SOPS-encrypted values, as the single common source across consumers.
- **One shared age identity** decrypts everything, and there is exactly one encrypted
  payload: tracked `secrets/secrets.json`. It is deliberately **flat JSON** so both
  `sops exec-env` (Terraform provider variables) and `sops-nix` (guest keys) can
  consume it without a format conversion. It currently holds
  `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE` and
  `NEURALWATT_API_KEY`; later homelab credentials go there too.
- Only the **public** recipient metadata (`.sops.yaml`, one `age1…` recipient) and the
  ciphertext are committed.
- All local private and plaintext inputs are consolidated inside this repository under
  `secrets/private/`, which is Git-ignored — `age-key.txt` is the single shared
  identity (mode 0600), and the superseded operator/guest age keys plus the old
  `terraform.env` are preserved there under `legacy/`. The old home-directory key paths
  and the two old ciphertext files are gone. A project secret or config input should not
  live in an unrelated home-directory path.
- Non-secret provider settings (endpoints, model names, feature flags, service
  enablement) stay plaintext Git configuration/inventory.
- Plaintext secrets must never appear in the Nix store, in `cloud-init`, in
  Terraform state, or in logs — a requirement on the design, and the reason delivery is
  `sops exec-env` / `sops-nix` rather than checked-in plaintext files.
- Delivery remains platform-specific (see `docs/nixos-agent-dev-design.md` §4);
  `sops-nix` is only the NixOS path.

Security tradeoff, stated plainly: with one shared identity, anyone who obtains the
VM's age key **and** the ciphertext can decrypt every secret in the file, including
the Proxmox API token. No per-consumer compartmentalisation remains. The user chose
that loss of isolation in exchange for simplicity. The corollary is a backup
obligation: `secrets/private/` is the only copy of the identity, it is not in Git, and
losing it makes every committed secret unrecoverable. Backing that directory up
off-repository is a documented requirement of this design, not a nicety.

Operator commands (the identity path is in-repo):

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit secrets/secrets.json
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops decrypt secrets/secrets.json
```

`sops decrypt` prints plaintext to the terminal: treat its output as a secret and
never paste, log or commit it. Day-to-day use is
`sops exec-env secrets/secrets.json 'terraform -chdir=terraform ...'`, which keeps
credentials in the process environment only.

Rotating the shared identity means generating a new age key, updating the single
recipient in `.sops.yaml`, and re-encrypting `secrets/secrets.json`; a guest rebuild
receives the same shared key, never a narrower one.

Scope is cross-platform, not guest-specific. The same encrypted-Git source must
serve every consumer in this project. The per-consumer delivery mechanism is
specified in `docs/nixos-agent-dev-design.md` §4: `sops exec-env` into the
Terraform process environment, `sops-nix` into root-controlled `/run/secrets` on
NixOS guests, root-only runtime secret files (or Compose/Podman secrets) for
standalone containers, and supported GitOps SOPS decryption if Kubernetes is ever
selected. No GitOps or container tooling is adopted by this decision.

Terraform caveat, stated so nobody relies on the wrong guarantee: Terraform
sensitive variables and sensitive resource arguments are still **plaintext in local
state**, and state backups inherit that. Sensitive values must therefore be kept out
of resource arguments wherever possible; provider credentials should preferably be
supplied through the process environment (never as variables that become
resource/state inputs). `sensitive = true` on an output redacts CLI text only — it
does not remove the value from state.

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

The selected T3 deployment path is recorded in `docs/nixos-agent-dev-design.md`
§2: headless `t3 serve`, using T3's OpenCode driver so OpenCode owns provider
credentials, with non-secret configuration plaintext in Git and credentials
encrypted. The implementation selects loopback `t3 serve` on
`127.0.0.1:3773` plus a managed policy (design §2); those units, ports and exposure
are static source, not runtime-verified behaviour.

### D9 — Graphical agent sandbox is a hard requirement (XFCE on X11)

`agent-dev` must be a graphical sandbox: the agent has to build applications and
drive/test their GUIs itself, over SSH, by launching apps, synthesizing input and
capturing screenshots. This is a mandatory acceptance requirement of the target,
not an optional later extra; the system cannot be called complete without runtime
GUI evidence.

Selected direction (design §2a): a standard lightweight **XFCE desktop on X11** — the
normal XFCE session with its session bus, plus standard screenshot and input tools.
A conventional desktop is chosen over a hand-assembled virtual X server because it
reduces agent confusion and application-compatibility risk. **No KDE/Plasma.**
Browsers and framework runtimes are added as needed through Nix, never by ad-hoc
in-guest installs. Any remote-access path must remain loopback-only or SSH-tunnelled;
a LAN-exposed remote desktop service is rejected.

Implemented in shared source, `nix/modules/desktop.nix`, imported by **both**
`agent-dev-image` and `agent-dev` (evidence 17):

- X11 with the XFCE desktop manager, resolved as **XFCE 4.20.4** at the pinned
  nixpkgs revision.
- LightDM with `defaultSession = "xfce"` and autologin of `agent`, so the VM console
  gets the normal XFCE session and its session bus without anyone logging in.
- `xdotool` (input synthesis and window queries), `maim` (X11 screenshots), `xclip`
  (clipboard), Firefox **160.0.1** (web-app tests), plus `xfce4-terminal` from the XFCE
  module.
- No Xvfb, Openbox, RDP, VNC or x11vnc is configured; the module opens no network
  listener and the SSH restrictions are unchanged (key-only `agent` login).

Rejected: the previous Xvfb + Openbox + optional `x11vnc` virtual-screen approach,
and RDP. **Nothing has run**: no session, application launch, input effect or
screenshot has been observed, so the GUI gate below is still open.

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
   including the D8 required tools and the D9 graphical session with its
   screenshot/input tooling; that session is implemented in `nix/modules/desktop.nix`
   but is not runtime-verified.
7. Deletion protection from both Proxmox and Terraform (D4).

Guest resource sizing stays at 8 vCPU, 12 GiB RAM, 200 GiB thin system disk unless
a later change justifies otherwise. The **image** root filesystem is 16 GiB
(`virtualisation.diskSize = 16384`) so the XFCE/X11/Firefox closure fits; the guest
grows the partition and filesystem to the 200 GiB disk on first boot.

## Resource scope

1. A pinned, self-built NixOS qcow2 uploaded from a local path with
   `proxmox_virtual_environment_file` and imported into the VM, checksum-verified at
   upload (`docs/nixos-agent-dev-design.md` §1). The HCL implements
   this path against `build/agent-dev.qcow2`; the evidence-18 build failed before its
   gates, the evidence-19 repair did not unblock the retry, and no valid artifact exists.
   The
   current pinned Debian download belongs to the transitional implementation and is
   not the target artifact.
2. `proxmox_virtual_environment_vm.agent_dev`: VMID 100, `local-lvm`, `vmbr0`,
   UEFI/q35, guest agent, no cloud-init in the target (D2).
3. Static address `192.168.1.211` requires confirmation as unused and a Huawei
   reservation before any apply.
4. No host networking changes, PCI passthrough, host reboots, storage deletion,
   migration of existing Docker services, or backups in this scope.

## Acceptance gates

### Before any apply

- From the repository root, each command wrapped as
  `sops exec-env secrets/secrets.json 'terraform -chdir=terraform ...'`:
  `fmt -check -diff`, `validate`, and
  `plan -detailed-exitcode -input=false` succeed.
- The plan shows only the intended resources and never prints the API token, the
  SSH private key, or a secrets value.
- The pinned nixpkgs revision, the built image artifact and its checksum are
  recorded before first use (design §1).
- The user reviews the plan and confirms `192.168.1.211` or selects a replacement.

Static/source acceptance is necessary but not sufficient: the source checks in
`README.md` pass, while the artifact gate has never been reached (evidence 18 failed
inside `nix build`, evidence 19 repaired one path and the retry failed on another) and
the storage read fault behind it is unresolved. GUI acceptance is runtime-only and
cannot be satisfied statically.

### Before the initial cutover

- A verified artifact exists: `tools/build-agent-dev.sh` succeeded, the store's
  registered NAR hash equals the computed hash, two SHA256 reads agree, and
  `qemu-img check` is clean. A quarantined store path is never uploaded or booted. A
  build that hits any mismatch must stop; a pass does not retroactively declare the
  read fault solved.
- The replacement is the explicit saved `-replace` plan from cutover step B, not a
  normal `apply`, and it shows exactly the VM delete+create plus the old Debian
  download deletion and new Nix image creation.
- `protection = false` is already applied by step A, and `prevent_destroy` is false
  only for that one replacement run. Both are restored in step C, and step C ends
  with a no-change plan.
- No direct Proxmox API write and no Terraform state surgery is used at any step.

### After an approved apply

- The VM exists with the approved CPU/RAM/disk, deletion protection enabled, and a
  follow-up plan reports no drift.
- The guest boots NixOS from the declared configuration; OpenSSH and the QEMU guest
  agent are active; Proxmox API reports the expected address.
- `agent` has sudo, working DNS, and outbound HTTPS.
- T3 Code server and OpenCode V2 are installed by default with their non-secret
  provider configuration present; no plaintext secret exists in the Nix store,
  state, `cloud-init`, or logs.
- **GUI runtime evidence (mandatory; statically configured, none observed)**: the
  XFCE on X11 session is active as `agent` with its session bus; a simple GUI
  application launches on that display; a harmless synthesized input produces an
  observable effect; a captured screenshot artifact (e.g. `maim`) is non-blank; any
  remote-access path is loopback-only or SSH-tunnelled; and a session/service restart
  plus an idempotent Nix redeploy retain the declared GUI configuration.
- Guest secrets arrive through `sops-nix` from `secrets/secrets.json` into
  root-controlled `/run/secrets` using the shared identity installed by
  `tools/bootstrap-agent-dev.sh`; nothing decrypted appears in the Nix store.
- The one-time desktop `Add Environment -> SSH` pairing to `agent@192.168.1.211` is
  done; later rebuild pairing is automatic over SSH.
- A destroy plan is still rejected by the lifecycle policy.

## Operational boundary

The agent may inspect and plan autonomously. Initial applies, replacement, and
destruction require user review. Host power, host networking,
authentication/permissions, deletion protection, state migration, and destruction
of the controller VM remain explicit-review operations even though the current
broad API role technically permits some of them.

The Debian-specific bootstrap instructions that produced today's guest are kept in
`README.md` as a historical record; they are not a target rebuild procedure.
