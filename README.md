# homelab-proxmox

Terraform for the Proxmox VE 9.2 `pve` node, plus the target NixOS guest
configuration for `agent-dev`.

Current reality, stated plainly: Terraform manages one **transitional** Debian VM
(VMID 100, `agent-dev`) that was applied on 2026-11-25. The NixOS guest is
implemented as **source-complete work in progress on branch `nixos-agent-dev-wip`,
unapplied**: the flake pins, guest modules (including the shared XFCE desktop), the
consolidated SOPS ciphertext, build/bootstrap scripts and Terraform wiring are in the
branch working tree and pass source review, but the source changes are **not yet
committed as an implementation commit** and no target-side artifact has been applied
or booted. `main` remains at `d7ae471`, which predates this implementation.

Two pieces are now implemented locally, not merely specified:

- **Secrets consolidation is complete** (evidence 16): one tracked ciphertext
  `secrets/secrets.json` with flat keys, one shared private identity at the Git-ignored
  `secrets/private/age-key.txt`, legacy plaintext/key inputs preserved and ignored under
  `secrets/private/legacy/`, and the old external key paths and old ciphertext files
  gone.
- **The XFCE sandbox is statically complete** (evidence 17): a shared
  `nix/modules/desktop.nix` imported by both configurations gives XFCE 4.20.4 on X11
  with LightDM autologin of `agent` on the VM console, plus `xdotool`, `maim`, `xclip`
  and Firefox.

What is still missing is runtime proof: GUI session/launch/input/screenshot evidence has
not been produced, the final image build (evidence 18) **failed before its integrity
gates and publication**, and an unresolved local storage read fault has never been
explained. That fault is **not solved**: one user-approved targeted repair made the
`icu4c-78.3` path match again, but the single retry failed on a different path with
three differing hashes (evidence 19), so this is not one bad cached path. The realistic
next options — Memtest86+ with reboot approval, or a build on another trusted Linux
machine — are not approved.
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
| `nix/` | Guest modules (including shared `desktop.nix`) and both host configurations (source on `nixos-agent-dev-wip`, unapplied) |
| `inventory/` | Non-secret guest facts and `agent` SSH public key, shared by NixOS and Terraform |
| `secrets/secrets.json` | **Tracked SOPS ciphertext**, the single secret source: flat JSON with `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY` |
| `secrets/private/` | Git-ignored local private material: the one shared identity `age-key.txt`, plus `legacy/` (preserved old age keys and `terraform.env`). Never committed; needs its own backup |
| `tools/build-agent-dev.sh`, `tools/bootstrap-agent-dev.sh` | Integrity-gated image build; later SSH-stdin age key plus full switch |
| `build/` | Git-ignored build output; currently no valid artifact |
| `docs/nixos-agent-dev-design.md` | Selected NixOS provisioning, tooling, secrets and bootstrap design (source on `nixos-agent-dev-wip`, blocked and unapplied) |
| `SPEC.md`, `STATUS.md` | Intended state, observed state |

All Terraform commands are run from the repository root. Provider credentials come from
`sops exec-env secrets/secrets.json`, using the shared identity at the Git-ignored
`secrets/private/age-key.txt`; nothing is sourced from a home-directory env file any more.

## Target architecture (source on `nixos-agent-dev-wip`, unapplied)

| Layer | Owns |
| --- | --- |
| Terraform (`terraform/`) | Proxmox VM hardware, disks, NICs, the pinned image artifact, deletion protection — no cloud-init in the target |
| NixOS configuration (`flake.nix`, `nix/`) | Guest OS, packages, configuration files, users, enabled/running services, including the MAC-matched static network and the XFCE desktop |
| SOPS + age (`.sops.yaml`, `secrets/`) | Common encrypted-secrets source in Git for Terraform credentials, NixOS guests, containers, and Kubernetes, using **one shared age identity** and one encrypted file; plaintext never in Nix store, cloud-init, state, or logs |

Required default guest tools: **T3 Code server** and **OpenCode V2**, with
provider-ready non-secret configuration in Git. The modules on
`nixos-agent-dev-wip` configure OpenCode 2.3.0 and `t3 serve` on loopback
`127.0.0.1:3773` with a managed policy; they are source only, not running
anywhere. Distribution choice for any VM other than `agent-dev` is deferred.

Mandatory graphical sandbox (design §2a), **statically implemented, runtime evidence
outstanding**:

- `nix/modules/desktop.nix` is imported by both `agent-dev-image` and `agent-dev`, so
  the first-boot image already carries a working display.
- It enables X11 with the XFCE desktop manager (**XFCE 4.20.4** on X11) and LightDM
  autologin of `agent` on the VM console, with `defaultSession = "xfce"` so autologin
  starts the normal XFCE session and its session bus.
- GUI tooling: `xdotool` (input synthesis), `maim` (X11 screenshots), `xclip`
  (clipboard), Firefox **160.0.1** (web-app tests), plus `xfce4-terminal` from the XFCE
  module.
- No Xvfb, Openbox, RDP, VNC or x11vnc is configured, no network listener is opened by
  the desktop module, and the SSH restrictions are unchanged (key-only `agent` login).
- Still unproven: that the session actually starts on this PVE/OVMF guest, that GUI apps
  launch, that synthesized input has an observable effect, and that screenshots are
  non-blank. The previous Xvfb + Openbox + optional `x11vnc` direction is **rejected**.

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
- NixOS source inputs (source on `nixos-agent-dev-wip`): nixpkgs
  `619c39f6eac5d1ed6b8f073a9414baf7034b2356`, sops-nix
  `d5abe5e53200ad48254e8e6bd95e6cef94e66577` (nixpkgs follows).
- Guest tools in that revision: OpenCode `2.3.0`, T3 Code `0.1.8`, XFCE `4.20.4`,
  Firefox `160.0.1`; the configured model id is `neuralwatt/mimo-v2.6-pro`.
- Guest image disk size: `virtualisation.diskSize = 16384` (16 GiB) in
  `nix/hosts/agent-dev-image.nix`, raised from 8 GiB so the XFCE/X11/Firefox closure
  and the first-boot system generation fit. The Terraform VM disk stays 200 GiB and the
  guest grows its partition/filesystem on boot.
- NixOS image artifact: **none**. `tools/build-agent-dev.sh` pins and records the
  sha256 and enforces mandatory NAR/raw integrity gates. The evidence-18 build failed
  before those gates (per-store-path NAR mismatch on `icu4c-78.3`); the approved
  evidence-19 `nix store repair` fixed that path and matched its registered hash, but
  the single retry failed on `…-nixos-26.11.20261122.619c39f` with three different
  hashes, so nothing was published. The previous artifact stays quarantined (see
  `STATUS.md`, evidence 12, 15, 18 and 19). No `latest` reference is acceptable.
- SSH keypair: `~/.ssh/homelab_agent_dev_ed25519` (ed25519, no passphrase),
  fingerprint `SHA256:hB1NG8KYzHDYYJn8KswI9Jcpco5qR5+TRkknYc1TQKI`.
  Only the `.pub` is read by Terraform (current) and by the NixOS configuration
  (target); the private key stays on this desktop.

## Prerequisites

1. Provider credentials inside the repository: the tracked ciphertext
   `secrets/secrets.json` holds `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`,
   `PROXMOX_VE_INSECURE` and `NEURALWATT_API_KEY`, and the single shared age identity
   that decrypts it lives at the Git-ignored `secrets/private/age-key.txt` (mode 0600).
   There is no home-directory env file and no external key path any more; Terraform
   gets its environment from `sops exec-env`. The same connection facts also stay
   documented in prose in `SPEC.md`.
2. **`secrets/private/` is the only copy of the age identity and must be backed up
   outside this machine.** Git never holds it, so a lost or wiped checkout plus a lost
   backup means every committed secret is unrecoverable.
3. `192.168.1.211` free on the LAN and **reserved on the Huawei router** for
   MAC `02:ad:de:00:00:64`.
4. `~/.local/bin` on `PATH`.
5. Terraform initialized in `terraform/` (`terraform -chdir=terraform init`), so
   provider metadata exists under `terraform/.terraform/`.

## Safe commands

Never echo a decrypted value: `sops exec-env` puts them in the Terraform process
environment only. Everything runs from the repository root.

```sh
cd ~/Projects/homelab-proxmox
export SOPS_AGE_KEY_FILE=secrets/private/age-key.txt
```

### Secrets (edit, inspect, rotate)

```sh
# edit ciphertext in place (never writes plaintext to disk)
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit secrets/secrets.json

# print plaintext to the terminal for a manual check
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops decrypt secrets/secrets.json
```

`sops decrypt` writes plaintext secrets to your terminal. Treat that output as a
secret: do not paste it into chat, a file, a commit, a ticket or a log, and clear the
scrollback afterwards. Prefer `sops exec-env` and inspect only key names
(`sops decrypt --extract` on a non-secret field, or `jq keys` on a redacted transform)
when you only need to confirm shape.

Backup is a manual, user-owned responsibility: copy `secrets/private/` (identity plus
`legacy/`) somewhere safe and offline. It is the recovery root for every tracked
secret; nothing in Git can reconstruct it.

### Inspect and plan (safe, current)

```sh
sops exec-env secrets/secrets.json 'terraform -chdir=terraform init -input=false -lockfile=readonly'
sops exec-env secrets/secrets.json 'terraform -chdir=terraform fmt -check -diff'
sops exec-env secrets/secrets.json 'terraform -chdir=terraform validate'
sops exec-env secrets/secrets.json 'terraform -chdir=terraform plan -detailed-exitcode -input=false -out=/tmp/opencode/agent-dev.tfplan'
# 0 = no changes, 2 = changes pending, 1 = error
sops exec-env secrets/secrets.json 'terraform -chdir=terraform show -no-color /tmp/opencode/agent-dev.tfplan' > /tmp/opencode/homelab-proxmox-plan.txt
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
sops exec-env secrets/secrets.json 'terraform -chdir=terraform apply /tmp/opencode/agent-dev.tfplan'
```

Apply is not part of this repository's routine checks. Initial applies,
replacement, and destruction require explicit user review.

### State backup

State contains the full VM model. Back it up without printing it:

```sh
umask 077
mkdir -p /tmp/opencode/homelab-proxmox-evidence
cp -p terraform/terraform.tfstate /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.$(date +%Y%m%dT%H%M%S)
chmod 600 /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.*
sha256sum terraform/terraform.tfstate /tmp/opencode/homelab-proxmox-evidence/terraform.tfstate.*
```

`sha256sum` output is safe to record; never `cat` the state.

## Source checks (static — artifact build running, nothing booted)

Recorded in evidence 09–17 and the implementation review. These are
**source/static acceptance only**: no image, boot, guest or service has been
verified, and no GUI runtime evidence exists.

| Check | Result |
| --- | --- |
| Independent reviewer, NixOS/secrets/tools scope | PASS after corrections |
| `nix fmt -- --check .` | exit 0 |
| `nix flake check` | exit 0 |
| `bash -n tools/*.sh` | ok |
| `shellcheck tools/*.sh` | no findings |
| `sops filestatus secrets/secrets.json` | `{"encrypted":true}` (evidence 16) |
| Old vs new secret values compared | 4 of 4 identical (evidence 16) |
| `sops exec-env secrets/secrets.json` provider env | passed (evidence 16) |
| `sops-nix` evaluation against `secrets/secrets.json` | passed (evidence 16) |
| XFCE module evaluation in both configurations | passed, XFCE 4.20.4 / Firefox 160.0.1 (evidence 17) |
| T3 managed-policy `policy check` | passed (pinned `t3code` 0.1.8) |
| OpenCode config acceptance | pinned 2.3.0 parses it; model id `neuralwatt/mimo-v2.6-pro` |
| `git diff --check` | clean |

`tools/build-agent-dev.sh` is designed to refuse publication when a read is bad,
so a failing build is an integrity signal, not a retry prompt. Evidence 18 failed in
`nix build` importing `…-icu4c-78.3` (cache/registered narHash vs host read); evidence 19
repaired that one path successfully, but the single retry then failed on
`…-nixos-26.11.20261122.619c39f` with three differing hashes. No artifact gate ever ran,
`build/` holds only `.build.lock`, and no further repair or retry is planned. Do not
upload, repair or boot the quarantined store path, and do not claim the artifact gate
passed.

## Fresh-start procedure (target — not yet executable end to end)

Ordered path from an empty host or replacement VM to the intended NixOS guest.
Steps marked **BLOCKED** or **UNVERIFIED** are unfinished work, and that is why this
project is not yet rebuildable.

1. **Prepare the Proxmox node** — as in `SPEC.md` "Verified Proxmox baseline":
   node `pve`, `local` storage accepting `import` content, `local-lvm`, `vmbr0`,
   API token `terraform@pve!provider`.
2. **Prepare the desktop** — Terraform `1.17.2` in `~/.local/bin`, the dedicated
   SSH keypair, and a Huawei DHCP reservation for `02:ad:de:00:00:64` /
   `192.168.1.211`.
3. **Clone and restore secrets** —
   `git clone <repo> && cd homelab-proxmox`, then restore `secrets/private/`
   (`age-key.txt` mode 0600, plus any `legacy/` material) from its offline backup.
   Without that identity the tracked ciphertext cannot be decrypted and no Terraform
   command can authenticate.
4. **Initialize with the injected environment** —
   `sops exec-env secrets/secrets.json 'terraform -chdir=terraform init'`. The
   provider reads `PROXMOX_VE_*` from that process environment only.
5. **Recover state if replacing** — restore the newest 0600 state backup to
   `terraform/terraform.tfstate` before planning; never start from a fresh empty
   state over existing resources. Any state migration is an explicit-review
   operation.
6. **BLOCKED — build and pin the image artifact** — `tools/build-agent-dev.sh`
   builds the `qemu-efi` image from the pinned flake and publishes
   `build/agent-dev.qcow2` only after its mandatory integrity gates pass (registered
   NAR hash equals the computed hash, two agreeing raw SHA256 reads, clean
   `qemu-img check`). Evidence 18 **failed before the gates**: `nix build` could not
   import store path `…-icu4c-78.3`, whose cache/registered narHash
   `sha256-2/DeFO9YSX7Lh5237xc9iSnBrUjANwH81j1O1Lp/5cQ=` differed from the host read
   `sha256-Ek6piEaIBxgzVAts5YsKtvFvCvArQLeL9SKDyWTKwcE=`. Evidence 19 then applied the
   single user-approved repair and retry: `nix store repair -L …-icu4c-78.3` succeeded
   and that path matched `sha256-2/DeFO9YS…`, but the one retry failed on
   `…-nixos-26.11.20261122.619c39f` — registered `sha256-rIXnWimZ…`, build read
   `sha256-jHe3Stm…`, independent recheck `sha256-3S+x9U4…`. So the fault is not one bad
   cached path. There is no artifact, symlink, sidecar, `qemu-img` result or valid plan,
   and `build/` contains only `.build.lock`. No further repair or retry was run, and
   path-by-path repair is not the plan.
7. **BLOCKER — host storage read fault, not solved** — read-only diagnostics are
   complete (evidence 13–15) and found no failing-NVMe evidence: SMART is healthy
   (`media_errors=0`, error-log entries 0, spare 100%, 11% used, self-test success) and
   root ext4 `errors_count=0`; kernel logs show no NVMe I/O, reset, timeout or MCE/EDAC
   errors this boot. The evidence-15 recheck shows the store paths match their registered
   NAR hashes while one frozen image inode has yielded six different raw SHA256 values,
   so stored content is intact and the **read path is still unreliable with an
   unexplained cause**. Evidence 18–19 add a second failing path with three disagreeing
   hashes; nothing identifies a failing component, so this does not prove hardware
   failure and does not exclude RAM/IMC/PCIe or unlogged ext4 damage. After evidence 15
   the user chose "Ignore and proceed" (skipping Memtest86+) and later approved exactly
   one repair plus one retry; both are done and the build is still blocked. Realistic
   next options, neither approved: Memtest86+ with reboot approval, or a build on another
   trusted Linux machine. No store deletion, bulk repair, `fsck`, memtest or reboot has
   been approved or performed.
8. **DONE locally — secrets are the single-file implementation** (evidence 16) —
   `.sops.yaml` holds one public age recipient, the tracked ciphertext is
   `secrets/secrets.json` (flat JSON: `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`,
   `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY`), and the single shared identity is
   `secrets/private/age-key.txt` (0600, Git-ignored). Old private material is preserved
   ignored under `secrets/private/legacy/`, and the old external key/env paths and old
   ciphertext files are gone. Because one key unlocks everything, that ignored
   directory is the only recovery root and must be backed up offline by the user.
   Values are read at use time with `sops exec-env`; provider credentials therefore
   stay in the process environment and out of HCL and resource arguments, though
   Terraform sensitive values would still be plaintext in local state.
9. **Review the artifact and the plan** — the artifact gate must pass, then
   `fmt`/`validate` and the plan through `sops exec-env` as shown above, with user
   review of the diff and of `192.168.1.211`. A normal plan/apply is not the cutover
   path (see below).
10. **Cut over with the reviewed A/B/C sequence** — then verify the base guest from
    inside: guest agent address reported by the API, `agent` sudo/DNS/HTTPS, OpenSSH
    active, a follow-up plan reporting no drift, and deletion guards still enforced.
11. **Bootstrap the full configuration** — `tools/bootstrap-agent-dev.sh` installs
    the guest age identity from `secrets/private/age-key.txt` over SSH stdin into
    `/var/lib/sops-nix/key.txt` (root 0600) and switches to `.#agent-dev`. Then verify
    T3/OpenCode are active and that `sops-nix` materialised `/run/secrets`. T3 needs a
    **one-time** desktop `Add Environment -> SSH` to `agent@192.168.1.211`; later
    rebuilds pair automatically over SSH. Host keys are TOFU (`accept-new`), so a
    rebuild needs `--replace-host-key` to drop the stale entry.
12. **Keep both deletion guards** (`protection = true`,
    `lifecycle { prevent_destroy = true }`) in every commit except the two reviewed
    cutover commits, and re-assert them in step C.
13. **UNVERIFIED — prove the graphical sandbox** — the desktop is implemented in
    source (`nix/modules/desktop.nix`: XFCE 4.20.4 on X11, LightDM autologin of
    `agent`, `xdotool`/`maim`/`xclip`/Firefox), but the mandatory GUI gate has **no
    runtime evidence**. As `agent`, confirm the XFCE session is active with its session
    bus, launch a GUI application, synthesize a harmless input and observe its effect,
    capture a non-blank screenshot with `maim`, and confirm a session/service restart
    plus an idempotent Nix redeploy retain the declared configuration. Suggested
    acceptance checks (over SSH, on the VM console session):

    ```sh
    pgrep -a xfce4-session                      # desktop session running
    echo "$DISPLAY"                             # normally :0 from LightDM autologin
    xdotool getactivewindow getwindowname       # input tooling can query X11
    maim -u /tmp/opencode/desktop-proof.png     # non-blank capture artifact
    systemctl status display-manager             # LightDM active
    ```

    These are checks to run after the cutover, not executed ones; no screenshot, input
    effect or session evidence exists yet.

The final system cannot be called complete, and this project cannot be called
rebuildable, until steps 6–13 pass on a real guest — including GUI runtime evidence.
Static checks alone are never sufficient for the graphical requirement.

### Cutover sequence A/B/C (reviewed checkpoints, none executed)

Prerequisites: a verified artifact and a passing artifact gate, plus user review of
`192.168.1.211`. Every Terraform invocation in every step runs as
`sops exec-env secrets/secrets.json 'terraform -chdir=terraform ...'`, so no credential
is exported by hand. A normal `terraform apply` is **forbidden** for the initial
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

- **Target guest unapplied; implementation source not yet committed.** The guest is
  Debian. The NixOS source on `nixos-agent-dev-wip` passes source review, but the
  implementation changes are still in the branch working tree, the final image build
  (evidence 18) failed before its gates and the approved repair/retry (evidence 19) did
  not unblock it, and nothing target-side has booted.
- **GUI sandbox is mandatory, statically implemented, runtime-unproven.** `agent-dev`
  must let the agent build and drive GUI applications over SSH (launch apps, synthesize
  input, capture screenshots). `nix/modules/desktop.nix` now supplies the selected
  stack — **XFCE 4.20.4 on X11** with LightDM autologin of `agent` on the console,
  plus `xdotool`, `maim`, `xclip` and Firefox (`docs/nixos-agent-dev-design.md` §2a,
  `SPEC.md` D9). No KDE/Plasma; Xvfb, Openbox, RDP and VNC are rejected and absent from
  the configuration. What is missing is evidence: no session has started, no app has
  launched, no input has been synthesized and no screenshot exists. The system must not
  be called complete without it.
- **Host storage read fault is unresolved; the build is blocked.** NAR/content
  mismatches were observed on unrelated store paths and the corrected clean build failed
  on `hwdb.bin`, but the evidence-15 recheck found those paths match their registered
  NAR hashes while one frozen image inode yielded six different raw SHA256 values — so
  full-file reads intermittently return wrong bytes and the cause is still unexplained.
  Read-only diagnostics (evidence 13–15) found no failing-NVMe evidence: SMART is
  healthy, root ext4 has zero errors, and this boot has no NVMe I/O, reset, timeout or
  MCE/EDAC errors; RAM/IMC/PCIe faults or unlogged ext4 damage are not excluded. After
  evidence 15 the user said **"Ignore and proceed"**, skipping Memtest86+ and the
  alternate-host build, and the build was attempted. It failed importing
  `…-icu4c-78.3` (registered/cache `sha256-2/DeFO9YS…` vs host read
  `sha256-Ek6piEa…`). The user then approved **one** targeted repair and **one** retry:
  `nix store repair -L …-icu4c-78.3` succeeded and that path matched again, but the
  retry failed on `…-nixos-26.11.20261122.619c39f` with registered
  `sha256-rIXnWimZ…`, build read `sha256-jHe3Stm…` and an independent third value
  `sha256-3S+x9U4…`. That rules out "one bad cached path"; it does not prove a hardware
  failure. No further repair or retry was run. Realistic next options, neither approved:
  Memtest86+ with reboot approval, or a build on another trusted Linux machine. Do not
  trust a single large-file hash from this host (the `21d2bc44` sidecar is invalid), do
  not delete or repair the store without approval, and note that concurrent builds and
  `qemu-img` are not established causes — the disposable-copy test excluded the latter.
- **`sda1` is a separate storage follow-up.** The ST2000DM008 media/downloads HDD has
  ext4 `errors_count=3` and a kernel `e2fsck` recommendation; it is not the build
  disk. Review it unmounted/offline as its own task; no `fsck`, repair or unmount has
  run.
- **Local state, no locking.** State is `terraform/terraform.tfstate`, mode 0600,
  Git-ignored. Do not run two applies at once; remote backend and locking are a
  deferred follow-up.
- **Secrets: single-file implementation, one shared key.** SOPS + age is the
  implementation, not a plan (`docs/nixos-agent-dev-design.md` §3–§5). `.sops.yaml`
  has one public age recipient; the only tracked ciphertext is
  `secrets/secrets.json` (flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY`); the single
  shared identity is Git-ignored `secrets/private/age-key.txt`; the old age keys and
  `terraform.env` are preserved ignored under `secrets/private/legacy/`. `sops
  filestatus`, `sops exec-env` and `sops-nix` evaluation pass, and old and new values
  matched 4 of 4 (evidence 16). The accepted cost is real: whoever holds that one key
  plus the ciphertext decrypts **every** secret, including the Proxmox API token. The
  key has never been deployed to a guest, and because it exists only on this machine
  the user must back `secrets/private/` up offline — Git cannot rebuild it.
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
