# STATUS

Last executed: 2026-11-26 (evidence 19); earlier evidence 2026-11-25. Machine: desktop
→ Proxmox VE 9.2.41 `pve` at `https://192.168.1.210:8006/`.

Current target: a **NixOS graphical agent sandbox** on `agent-dev`, configured from
Git, with T3 Code server + OpenCode V2 by default, SOPS-based secrets, and a
**mandatory** graphical desktop the agent can drive over SSH (**XFCE on X11**, with
standard screenshot/input tooling). That target exists as **source on
`nixos-agent-dev-wip`, unapplied**: source review and static checks pass, the secrets
consolidation (evidence 16) and the XFCE module (evidence 17) are implemented locally,
and the final image build (evidence 18) **failed before its integrity gates and
publication** — but the implementation changes
are not yet committed as an implementation commit, no artifact exists, and
nothing has booted. **GUI runtime evidence is still required and does not exist.**
An unresolved local storage read fault intermittently returns wrong bytes on full-file
reads; it is **not solved**. The user-approved targeted repair (evidence 19) fixed the
one `icu4c-78.3` path, but the single retry then failed on a different `nixos-26.11`
path with three differing hashes, so the build remains blocked and the realistic next
options are Memtest86+ (reboot approval) or another trusted Linux builder.
This file records what was actually executed and verified, and separates that from
source-only acceptance. Terraform files live in `terraform/`; every Terraform command
runs through `sops exec-env secrets/secrets.json 'terraform -chdir=terraform ...'`.

## 2026-11-26 — Targeted repair and one retry: still failing, not one bad path (evidence 19)

Evidence 19; the user approved **one** targeted store-path repair and **one** build
retry, both of which were executed exactly once. No artifact exists and the build
remains blocked.

- **Repair succeeded.** `nix store repair -L
  /nix/store/f6sc8iqwxy7ig3lqi07as1pz5mag109i-icu4c-78.3` re-fetched the path from the
  cache, and its computed hash then matched the registered
  `sha256-2/DeFO9YSX7Lh5237xc9iSnBrUjANwH81j1O1Lp/5cQ=`.
- **The single retry failed on a different path.** The build then failed on
  `/nix/store/mi52sskh03ahgdjmy0dz5j1lr63q9vmx-nixos-26.11.20261122.619c39f`:
  registered `sha256-rIXnWimZ8F/4QWgDlJJxcviHxWruT+PT28TRz7ty8UA=`, build-side read
  `sha256-jHe3Stm/ostpUm7FXeyQ0WbUOncOl9WTqRGecEL0y4I=`, and an independent recheck
  computed a **third** value `sha256-3S+x9U4…` (full hash in the evidence file).
- **What this establishes:** the corruption is **not isolated to one bad cached path**.
  Three independent reads of one path disagreeing, on a second path, is the same
  read-layer fault recorded in evidence 15 — content may be repairable in place while
  reads stay unreliable. It does **not** prove a hardware failure, and no failing
  component has been identified.
- **No further repair or retry was run.** Path-by-path repair is not the plan; it was a
  single approved probe and it did not clear the blocker.
- **Still nothing produced:** no artifact, symlink, sidecar, `qemu-img` result or valid
  replacement plan. `build/` contains only `.build.lock`, and no artifact gate has run.
- **Realistic next options, neither approved:** Memtest86+ with reboot approval, or a
  build on another trusted Linux machine. Do not claim the issue solved or hardware
  proven, and do not propose continued path-by-path repairs as a solution.

## 2026-11-25 — Final image build failed before the integrity gates (evidence 18)

Evidence 18; complete but **failed**, so no artifact exists. After evidence 15 the user
said **"Ignore and proceed"**, so Memtest86+ (reboot approval) and the comparison build
on another trusted Linux machine were **not** performed, and the build was attempted on
this host anyway.

- **Failure:** `nix build` failed importing store path
  `f6sc8iqwxy7ig3lqi07as1pz5mag109i-icu4c-78.3`. The registered/cache `narHash` is
  `sha256-2/DeFO9YSX7Lh5237xc9iSnBrUjANwH81j1O1Lp/5cQ=` but the host read produced
  `sha256-Ek6piEaIBxgzVAts5YsKtvFvCvArQLeL9SKDyWTKwcE=`. Host-side `nix hash path`
  (that is, a read of the already-imported path) confirmed the latter, so the mismatch
  is real on this host and not a cache-metadata artefact.
- **Nothing was produced:** no artifact, symlink, sidecar, `qemu-img` result or valid
  replacement plan. `build/` contains only `.build.lock`. The failure happened before
  any of the artifact gates (NAR/raw/`qemu-img`) could run, so no gate result — pass or
  fail — exists.
- **No repair, no rerun at that point** (superseded by evidence 19 above, which repaired
  this one path and made the single approved retry).
- **Interpretation: still unresolved, and now reproducible on a third store path.**
  The evidence-15 facts stand: store content matches its registered NAR hashes while one
  frozen image inode produced six different raw SHA256 values. This failure is
  consistent with the same unexplained read-path fault on this host but does not
  identify its cause (DRAM, NVMe/PCIe, CPU/cache or kernel remain candidates).
- **Next step then:** one targeted store-path re-download/repair plus one retry. The
  user later approved exactly that, and evidence 19 records what happened.
- **Rules unchanged:** no store deletion, no bulk repair, no `fsck`, no memtest, no
  reboot without explicit approval. Do not trust any single large-file hash from this
  host, and do not quote an artifact sha256 — none exists.

## 2026-11-25 — XFCE desktop implemented in shared source (static, evidence 17)

Source/static work on `nixos-agent-dev-wip`; no build, Terraform, VM or guest change.
No GUI runtime evidence was produced.

- **One shared module:** `nix/modules/desktop.nix` is imported by both
  `agent-dev-image` (first boot) and `agent-dev` (full configuration), so the display
  exists from the first boot rather than only after bootstrap.
- **Stack as implemented:** X11 with the XFCE desktop manager (**XFCE 4.20.4** at the
  pinned nixpkgs revision), `services.displayManager.defaultSession = "xfce"`, and
  LightDM autologin of `agent` on the VM console — a normal XFCE session with its
  session bus, not a hand-wired X server.
- **Tooling:** `xdotool` (input synthesis/window queries), `maim` (X11 screenshots),
  `xclip` (clipboard), Firefox **160.0.1**, plus `xfce4-terminal` from the XFCE module.
- **Excluded:** no Xvfb, Openbox, RDP, VNC or x11vnc anywhere in the configuration; the
  module opens no network listener and the SSH restrictions are unchanged (key-only
  `agent` login).
- **Disk sizing:** the image now sets `virtualisation.diskSize = 16384` (16 GiB) in
  `nix/hosts/agent-dev-image.nix` because the graphical closure plus the first-boot
  system generation did not fit comfortably in 8 GiB. The **Terraform** VM disk remains
  200 GiB and the guest grows its partition/filesystem on boot.
- **Still open (mandatory):** no session has started, no GUI app has launched, no input
  has been synthesized and no screenshot exists. Acceptance requires exactly those
  observations on a real guest, plus restart/idempotency, and cannot be satisfied
  statically.

## 2026-11-25 — Secrets consolidated to one file and one key (local, evidence 16)

Local migration only on `nixos-agent-dev-wip`; no build, Terraform, VM or guest change,
and no secret value is reproduced here.

- **Single tracked ciphertext:** `secrets/secrets.json`, SOPS-encrypted, flat JSON with
  exactly `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`,
  `NEURALWATT_API_KEY`. `.sops.yaml` now carries one public age recipient.
- **Single private identity:** `secrets/private/age-key.txt` (mode 0600, Git-ignored,
  `git check-ignore` confirmed). Superseded operator and guest age keys plus the old
  `terraform.env` are preserved, still ignored, under `secrets/private/legacy/`.
- **Old layout removed:** the earlier external key paths
  (`~/.config/sops/age/keys.txt`, `~/.config/homelab-proxmox/age/agent-dev.txt`) and
  the old ciphertext files `secrets/terraform.env` and `secrets/agent-dev.yaml` are
  gone.
- **Verification:** old and new values matched **4 of 4**, `sops filestatus` reports
  `{"encrypted":true}`, `sops exec-env secrets/secrets.json` produced the provider
  environment Terraform needs, and the `sops-nix` evaluation against the same file
  passed.
- **Commands and warning:** `SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit
  secrets/secrets.json` edits ciphertext in place; the same prefix with
  `sops decrypt secrets/secrets.json` prints plaintext to the terminal, which must never
  be logged, pasted or committed. Routine Terraform use is `sops exec-env`.
- **Accepted tradeoff:** one key plus the ciphertext decrypts everything, including the
  Proxmox API token; no per-consumer isolation remains, and the user accepted that for
  simplicity. Consequence: `secrets/private/` is the only copy of the recovery
  identity, is not in Git, and **must be backed up offline** by the user — losing it
  makes every committed secret unrecoverable.
- **Not done:** no identity has been installed on a guest, `sops-nix` has not activated
  on a real system, and no backup copy of `secrets/private/` has been verified.

## 2026-11-25 — Store recheck: content intact, reads unreliable (read-only)

Bounded, read-only recheck on `nixos-agent-dev-wip`; no Nix, Terraform, VM, guest or
secret change, and **no build was run**. Evidence 15.

- **Both paths now match their registered NAR hash.** `hwdb.bin` (inode 27834286,
  file size 13,880,418, `ctime` 17:08:25 unchanged, not re-registered) has
  `nix hash path` = `sha256-oPMOSlOifMYE39ofOoHoKFGgd5NvnXsWoWb0zRukp9g=` = registered
  `narHash`, and its raw SHA256 `f5f74e6d…` agreed across two `sha256sum` reads and
  `openssl dgst -sha256`. The quarantined image directory (`08dd…`) matched its
  registered `narHash` `sha256-j6K1Jq2v2S5bnbAoML0k2OSjpkFWEJOhm4yUT9jp0Is=` and
  `narSize` 7,209,223,000 by **two independent NAR serialisations**
  (`nix hash path` and `nix-store --dump | sha256sum`), with `registrationTime`
  17:21:15Z unchanged since the build.
- **The read layer is still unreliable, and the earlier mismatch stays unexplained.**
  The same image inode (qcow2 inode 3848380, `ctime`/`mtime`/size/mode/links frozen,
  no writer holding either path open) has produced **six different raw SHA256
  values** this session: `21d2bc44` (build sidecar, 17:21), `b6961af6` (17:38),
  `d13e4b4a` (17:52), `510490ea` (17:57), and `2e26b55a` (18:05 and 18:07, stable
  within each invocation). Because a NAR hash determines the content and both
  serialisations equal the registration, the stored bytes are the original ones and
  every other raw value came from a bad read. Candidate causes — DRAM, NVMe/PCIe read
  path, CPU/cache, or a kernel-level fault — are none excluded.
- **Interpretation: intact store, unresolved read fault — not solved.**
  - Do **not** delete or repair the store paths: nothing in the store is damaged.
  - Do **not** claim the issue is solved and do **not** build on this host yet: a
    full-file read still returns wrong bytes on both a 13 MB and a 7.2 GB file.
  - The current raw image SHA256
    `2e26b55a610ac219dc9fefa9f9a5a1c607ef98573e0103f1209c24821a170704` must **not** be
    treated as a trusted build sidecar; the earlier sidecar `21d2bc44` is invalid.
    The authoritative identity is the Nix registration.
- **Diagnostics stay as recorded in evidence 14.** Unprivileged UDisks2 SMART and
  current-boot kernel logs remain clean (no critical warning, `media_errors=0`,
  error-log entries 0, self-test success; no NVMe I/O, reset, timeout or MCE/EDAC
  errors). That clean read-only data does not explain the intermittent bad reads and
  does not exclude silent corruption or a RAM/IMC/read-path fault.
- **Next choices unchanged:** Memtest86+ (requires separate reboot approval) or a
  comparison build on another trusted Linux build host. No `fsck`, store repair,
  reboot, memtest or build was performed.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors (docs only) |

Evidence: `/tmp/opencode/homelab-proxmox-evidence/15-current-store-recheck.log`
(mode 0600).

## 2026-11-25 — NixOS implementation, first publication (superseded in part)

**Partly superseded:** the two ciphertext files listed below were replaced by the
single `secrets/secrets.json` plus shared key (evidence 16), the shared XFCE module was
added (evidence 17), and the artifact section is superseded by the failed build and the
repair/retry (evidence 18 and 19). The rest — module layout, tooling, Terraform
wiring — still stands.

Work is committed and pushed on branch `nixos-agent-dev-wip`; `main` remains at
`d7ae471`. **No Proxmox or guest change occurred during this work** and nothing was
applied; the live VM is still the Debian guest described below.

Committed on that branch:

- `flake.nix` / `flake.lock` pin nixpkgs
  `619c39f6eac5d1ed6b8f073a9414baf7034b2356` and sops-nix
  `d5abe5e53200ad48254e8e6bd95e6cef94e66577`; outputs `agent-dev-image` (minimal,
  secret-free first boot) and `agent-dev` (full, sops-nix + T3).
- `inventory/agent-dev.json` + `inventory/agent-dev.pub`.
- `.sops.yaml` plus the then-current ciphertext `secrets/terraform.env` and
  `secrets/agent-dev.yaml` (both removed by the evidence-16 consolidation).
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

### Artifact/build — superseded by the evidence-18 build

- The original qcow2 (`08dd…-nixos-disk-image`) was **quarantined** after its content
  appeared to no longer match the registered NAR hash. The evidence-15 recheck found
  the store paths now match their registration again, so the stored content is intact
  and the mismatch was at the read layer, not in the store. Stale
  `build/agent-dev-image`, `build/agent-dev.qcow2` and its sidecar were removed so
  nothing can pick them up; the old build sidecar `21d2bc44` is invalid.
- The corrected clean build failed with an `hwdb.bin` hash mismatch (registered
  `sha256-oPMOSlO…` vs computed `sha256-tvZD+L…`), and NAR/content mismatches also
  occurred on unrelated store paths. Evidence 12 and 15 show that same `hwdb.bin`
  currently hashes to its registered value, so the failure was a bad read, not a
  damaged file. Intermittent wrong reads remain unresolved.
- `qemu-img` did not cause it: the disposable-copy test showed `info`/`check` are
  read-only. Concurrent builds are **not** established as the root cause.
- Read-only host storage diagnostics are **complete** (evidence 13–15): no available
  SMART or kernel evidence identifies a failing NVMe. That does not rule out silent
  corruption, RAM/IMC faults or unlogged ext4 damage. No store deletion, memtest,
  `fsck` or reboot has been approved or performed.
- The position recorded here (no build on this host until the read fault is explained)
  was **overridden by the user's "Ignore and proceed" decision** after evidence 15.
  The build was then attempted and **failed before its gates** on an `icu4c-78.3`
  store-path mismatch; see the evidence-18 section at the top. No artifact or valid
  replacement plan exists.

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

## 2026-11-25 — Graphical sandbox requirement recorded (documentation only, superseded)

**Superseded by the decision update below:** the Xvfb + Openbox + `x11vnc` direction
recorded in this section no longer applies; XFCE on X11 is the selected target. The
section is kept as history of when the requirement became mandatory.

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
  desktop storage read fault (evidence 12–15); no GUI runtime evidence
  exists. The current live VM was not inspected for this change.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors (docs only) |

## 2026-11-25 — Authoritative decisions updated: one-key secrets and XFCE (documentation only)

Documentation-only change on `nixos-agent-dev-wip`; no Nix, secrets, script,
Terraform or guest change, and nothing ran against Proxmox or the VM. The user's new
decisions supersede the earlier per-context-identity and Xvfb/Openbox design.

- **Secrets: ONE shared age identity, ONE encrypted file.** Target layout is tracked
  ciphertext `secrets/secrets.json` — flat JSON so `sops exec-env` can inject
  Terraform provider variables and `sops-nix` can consume guest keys — holding every
  homelab provider credential, initially Proxmox and Neuralwatt. Only public
  recipient metadata and ciphertext are committed. Local private/plaintext material
  is consolidated in-repo under Git-ignored `secrets/private/`, especially
  `secrets/private/age-key.txt`; the user will back that material up separately.
  Stated tradeoff: one shared key means anyone who obtains the VM key plus the
  ciphertext can decrypt every secret, including Proxmox credentials; the user
  prioritises simplicity.
- **Local inputs belong in the repository.** Project secrets/config inputs must be
  discoverable inside the repo rather than scattered in home-directory paths;
  non-secret configuration stays ordinary committed code/inventory; private material
  stays uncommitted under `secrets/private/` and needs explicit `git check-ignore`
  proof. Unrelated desktop application config is not touched or migrated.
- **GUI: XFCE on X11 replaces Xvfb + Openbox.** A standard lightweight XFCE desktop
  with a normal session and session bus plus standard screenshot/input tools is
  selected to reduce agent confusion and application-compatibility risk; no
  KDE/Plasma. Xvfb/Openbox/`x11vnc` are rejected. Exact display-manager,
  autologin/console and remote-access Nix wiring must be verified against the pinned
  nixpkgs before implementation; no option name is asserted and no session is claimed
  to exist. The mandatory GUI acceptance tests are unchanged: launch an app,
  synthesize input and observe its effect, capture a non-blank screenshot, standard
  desktop session active as `agent`, plus restart/idempotency evidence.
- **Implemented since:** both decisions are now implemented locally — the secrets
  consolidation in evidence 16 and the XFCE module in evidence 17. At the time of this
  section neither existed in source; that earlier state is why it was recorded as
  not claimed.
- **Storage blocker unchanged and separate:** read-only host storage diagnostics are
  recorded in the 2026-11-25 storage section below (evidence 13–14). No hardware
  failure is identified, no store deletion/memtest/`fsck`/reboot is approved, and no
  image artifact can be built.

| Command | Exit | Result |
| --- | --- | --- |
| `git diff --check` | 0 | no whitespace errors (docs only) |

## 2026-11-25 — Host storage diagnostics completed (read-only, no hardware failure identified)

Documentation-only record on `nixos-agent-dev-wip`; no Nix, Terraform, VM, guest or
secret change. Every diagnostic step was read-only: nothing was repaired, deleted,
rebooted or unmounted.

### Privilege failure and kernel logs

- The sudo SMART attempt failed because the supplied credential was rejected on every
  prompt (`Sorry, try again.`, three attempts at 23:39:21/23/30). Default
  `pam_faillock` `deny=3` then locked the account for 600 s. No further sudo retry
  occurred and no faillock reset was performed, so `smartctl`/`nvme smart-log`/
  `nvme error-log` were not collected (`nvme-cli` is not installed on the host
  either).
- Current-boot kernel logs were still collected as UID 1000 via `journalctl -k`:
  zero NVMe I/O, reset, timeout or ext4 errors on the root device; no MCE or EDAC
  hardware-error records; EDAC exposes no MC instances (non-ECC platform). One
  `clocksource: Watchdog remote CPU 11 read timed out` message at boot is not
  established as related.

### Correction to the earlier scope note

- `/nix` is intentionally absent because this project uses nix-portable. The physical
  store is
  `/home/kevin/.local/share/homelab-proxmox/nix-portable/.nix-portable/nix/store`,
  on `/dev/nvme0n1p2` ext4 (device 10302, the same device as `/`). Host-side
  `nix hash path`/`sha256sum` reads mismatched on that store; that must not be
  attributed to a guest or image builder.

### Unprivileged SMART data

- Read-only UDisks2 `NVMe.Controller.SmartGetAttributes` via `busctl` succeeded with
  fresh data (`SmartUpdated` current): critical warning none; `media_errors=0`;
  `num_err_log_entries=0`; `unsafe_shutdowns=55`; `percent_used=11%`;
  `available_spare=100%` (threshold 10%); 3100 power-on hours; 624 power cycles;
  ~157.7 TB read / ~100.3 TB written; temperatures ~33.6/30.8 °C with zero warn/crit
  time; self-test status success. No self-test was initiated.
- Root ext4 `errors_count=0`.

### Interpretation and next choices

- No available SMART or kernel evidence identifies a failing NVMe. This does **not**
  rule out silent corruption, RAM/IMC faults, or ext4 damage that has not been
  logged.
- No valid image build should be attempted yet. The next explicit choices are
  Memtest86+ (requires separate reboot approval) or a comparison build on another
  trusted Linux machine. An NVMe long self-test or an offline filesystem check would
  be separate reviewed operations and has not been done.

### Separate finding — sda1

- The unrelated HDD `sda1` (ST2000DM008, media/downloads; not the build disk) has
  ext4 `errors_count=3` and a kernel recommendation to run `e2fsck`. It is recorded
  as a distinct follow-up needing unmounted/offline review, not as evidence against
  the NVMe. No `fsck`, repair or unmount was run.

### Unchanged target decisions

- Superseded by evidence 16 and 17: one shared age key plus one
  `secrets/secrets.json`, and XFCE on X11, are now **implemented in source** (secrets
  locally and fully verified; XFCE statically, without runtime evidence). At the time
  of the storage diagnostics both were still unimplemented.

Evidence:
`/tmp/opencode/homelab-proxmox-evidence/14-privileged-storage-diagnostics.log`
(mode 0600).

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

Recorded in `SPEC.md`; none of the target items below is applied, though source now
exists on `nixos-agent-dev-wip` where noted:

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
  `docs/nixos-agent-dev-design.md` §2. The source specifies loopback `t3 serve` on
  3773 and a managed policy; runtime remains unverified.
- A graphical agent sandbox is **mandatory** (`SPEC.md` D9, design §2a):
  **XFCE 4.20.4 on X11** with its session bus, LightDM autologin of `agent`, and
  `xdotool`/`maim`/`xclip`/Firefox, implemented in shared `nix/modules/desktop.nix`
  (evidence 17). No KDE/Plasma; Xvfb, Openbox, `x11vnc`, RDP and VNC are rejected and
  absent. Statically complete, but **no runtime evidence exists**.
- SOPS + age is the implemented common encrypted-Git secrets source (not
  `git-crypt`), scoped beyond the guest to Terraform provider credentials and future
  container/Kubernetes VMs: **one shared age identity** at
  `secrets/private/age-key.txt`, one flat tracked `secrets/secrets.json`, private
  material in-repo under Git-ignored `secrets/private/` (evidence 16). Per-platform
  delivery and the scripted key bootstrap are in `docs/nixos-agent-dev-design.md`
  §3–§5. The shared key is the accepted simplicity tradeoff and the ignored directory
  is the only recovery copy, so it needs an offline backup.
- Local Terraform backend/state remains; remote backend and locking are deferred.
  No hardening pass: `required_version`, `ignore_changes`, provider
  privileges/TLS, CI, and scanners are unchanged.

## Live VM (historical record, last verified 2026-11-25)

Transitional Debian guest as last observed; not the target and not re-inspected for
later documentation changes. The NixOS target exists only as source on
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
- `13-storage-diagnostics.log` (mode 0600; read-only storage diagnostics, first pass;
  no hardware failure proven)
- `14-privileged-storage-diagnostics.log` (mode 0600; rejected sudo SMART attempt,
  faillock lockout, current-boot kernel/EDAC/MCE review, nix-portable store location
  correction, unprivileged UDisks2 NVMe SMART data and root ext4 error count)
- `15-current-store-recheck.log` (mode 0600; bounded read-only recheck — `hwdb.bin`
  and the quarantined image dir match their registered NAR hashes, two independent
  NAR serialisations of the image agree, six differing raw SHA256 values from one
  frozen inode, current raw `2e26b55a…` and the invalid `21d2bc44` sidecar)
- `16-secrets-consolidation.log` (mode 0600; single ciphertext `secrets/secrets.json`
  with four flat keys, one shared identity at `secrets/private/age-key.txt`, legacy
  inputs preserved ignored, old external key/env paths and old ciphertext removed,
  4-of-4 value match, `sops exec-env` and `sops-nix` evaluation pass)
- `17-xfce-desktop.log` (mode 0600; shared `nix/modules/desktop.nix`, XFCE 4.20.4 on
  X11, LightDM autologin of `agent`, `xdotool`/`maim`/`xclip`/Firefox 160.0.1, 16 GiB
  image disk, no Xvfb/Openbox/RDP/VNC; no runtime GUI evidence)
- `18-final-image-build.log` (mode 0600; **failed** — `nix build` could not import
  `…-icu4c-78.3`, registered/cache narHash `sha256-2/DeFO9YS…` vs host read
  `sha256-Ek6piEa…`, confirmed by host-side `nix hash path`; no artifact, symlink,
  sidecar, `qemu-img` result or valid plan, `build/` holds only `.build.lock`)
- `19-targeted-repair-retry.log` (mode 0600; user-approved single
  `nix store repair -L …-icu4c-78.3` succeeded from cache and then matched
  `sha256-2/DeFO9YS…`; the one retry failed on
  `…-nixos-26.11.20261122.619c39f` with registered `sha256-rIXnWimZ…`, build read
  `sha256-jHe3Stm…` and an independent third value `sha256-3S+x9U4…` (full hash in the
  file); no further repair or retry, no artifact)

Note: the first SSH readiness loop failed on a zsh quoting mistake in the retry
helper (the whole option string was passed as one `-i` argument). No
configuration changed; the loop was rerun with explicit `ssh -i ... -o ...`
arguments and connected on the first attempt of the retry
(`02-guest-wait-ssh.log`).

## Unresolved / follow-ups

- **Target guest unbuilt and unapplied**: the NixOS flake, modules, SOPS ciphertext
  and tooling are on `nixos-agent-dev-wip` and pass source review, but the
  implementation is not yet committed as an implementation commit, the final image
  build (evidence 18) failed before its gates and the evidence-19 repair/retry did not
  unblock it, and no artifact exists. The project is
  not yet rebuildable to the intended state (`README.md` "Fresh-start procedure",
  steps 6–13).
- **GUI sandbox is mandatory, statically implemented, runtime-unproven**: the shared
  `nix/modules/desktop.nix` supplies **XFCE 4.20.4 on X11** with LightDM autologin of
  `agent`, `xdotool`, `maim`, `xclip` and Firefox, imported by both configurations.
  What is missing is evidence: no session start, GUI app launch, observable input
  effect, non-blank screenshot, or restart/redeploy retention has been observed.
  Blocks completion independently of the build. Xvfb, Openbox, `x11vnc`, RDP and VNC
  are rejected and absent.
- **Host storage read fault unresolved; the build is still blocked**: the
  recheck (evidence 15) shows `hwdb.bin` and the quarantined image path match their
  registered NAR hashes, but the same image inode has yielded six different raw SHA256
  values with frozen metadata and no writer, so full-file reads intermittently return
  wrong bytes. The store paths must not be deleted or repaired without approval, and the
  issue is not solved. Evidence 18 failed at store-path import (`icu4c-78.3`); the user
  then approved **one** targeted repair and **one** retry — the repair made that path
  match `sha256-2/DeFO9YS…`, and the retry failed on `…-nixos-26.11.20261122.619c39f`
  with registered `sha256-rIXnWimZ…`, build read `sha256-jHe3Stm…` and an independent
  third value `sha256-3S+x9U4…` (evidence 19). That shows the fault is not one bad
  cached path; it does not prove a hardware failure. No further repair or retry was run
  and path-by-path repair is not the plan. Read-only diagnosis (evidence 13–14) found no
  failing-NVMe evidence: SMART is healthy, kernel logs are clean and root ext4 has zero
  errors, but DRAM/IMC/PCIe/kernel faults and unlogged ext4 damage are not excluded.
  Realistic next options, neither approved: Memtest86+ with reboot approval, or a build
  on another trusted Linux machine. Do not trust any single large-file hash from this
  host (the `21d2bc44` sidecar is invalid).
- **`sda1` needs its own review**: the ST2000DM008 media/downloads HDD has ext4
  `errors_count=3` and a kernel `e2fsck` recommendation. It is not the build disk;
  review it unmounted/offline as a distinct follow-up. No `fsck`, repair or unmount
  has run.
- **T3 Code / OpenCode exist as source, not runtime**: the headless
  `t3 serve` (loopback 3773, managed policy, OpenCode driver) and pinned OpenCode
  2.3.0 config pass static checks, including the T3 `policy check`. No service has
  started, no guest has booted, and no provider-authenticated request has run.
- **Secrets are consolidated but not deployed or backed up**: `.sops.yaml` has one
  public recipient, `secrets/secrets.json` is the only tracked ciphertext (four flat
  keys), `secrets/private/age-key.txt` is the one shared identity, and legacy material
  sits ignored under `secrets/private/legacy/` (evidence 16). No identity has been
  installed on a guest, `sops-nix` has not activated on a real system, and no verified
  backup of `secrets/private/` exists — that directory is the only recovery copy.
  Terraform sensitive variables/arguments are still plaintext in local state, so
  provider credentials stay in the process environment via `sops exec-env`.
- **Manual/external rebuild gaps, not solved**: local desktop toolchain installation
  and initial secret generation are not codified; the shared age identity's offline
  backup is the user's responsibility and is not yet verified; the one-time T3 desktop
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
