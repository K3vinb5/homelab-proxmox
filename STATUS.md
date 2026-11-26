# STATUS

Last executed: 2026-11-26 (evidence 20–29). Branch `ansible-agent-dev`.
Machine: desktop → Proxmox VE 9.2.41 `pve` at `https://192.168.1.210:8006/`.

Current target: one Debian 13 `agent-dev` guest managed by Terraform for infrastructure,
an API-only NoCloud seed for first boot, and Ansible for packages, files and services.
OpenCode `2.4.1` and T3 `0.1.12` are required default tools; XFCE on X11 is the mandatory
graphical sandbox; SOPS + age is the single secret source.

**The current in-place VM is deployed and live-verified.** Standard kernel only, XFCE/X11
with observed input and a real screenshot, T3 and OpenCode running, provider request
answered, SSH key-only with no root login, idempotent Ansible, zero failed units, clean
Terraform plan. **Full rebuildability is NOT proven:** no from-scratch replacement has
been executed. That remains a separately approved three-apply protected replacement, and
the destroy/rebuild acceptance gate is still open.

## 2026-11-26 — Static implementation checks pass (evidence 20)

Twenty checks passed, with no Proxmox change and no secret value printed:

- Branch `ansible-agent-dev`; `git diff HEAD --check` clean.
- Tool pins read from `ansible/uv.lock`: `ansible-core` `2.21.6`, `ansible-lint`
  `26.11.1`, `yamllint` `1.38.0`, `pycdlib` `1.22.0`, `shellcheck-py` `0.11.0.1`;
  `community.sops` `2.5.1`; local `sops 3.13.3`.
- `sops filestatus secrets/secrets.json` → `{"encrypted":true}`; all four expected keys
  present and non-empty (names only).
- SSH key relocation: `secrets/private/agent-dev_ed25519` is mode 0600 and its derived
  public key matches `inventory/agent-dev.pub`; the old home-directory private key was
  removed; no private key is tracked. `secrets/private/legacy/` was removed after
  verification.
- Snapshot archive: `trixie`, `trixie-updates` and `trixie-security` Release files at
  timestamp `20261124T000000Z` returned HTTP 200.
- Artifact hashes and archive layouts match the pins for OpenCode `2.4.1` and T3 `0.1.12`.
- Seed ISO built and reopened for verification: volume ID `CIDATA`, Joliet/Rock Ridge
  names and file contents verified, SHA256 sidecar OK.
- Inventory parses as JSON with the intended VMID, name, MAC and network facts.
- All three playbooks pass `--syntax-check`; Ansible lint and yamllint pass; the shell
  scripts pass `bash -n` and `shellcheck`; the seed builder compiles.

These are static checks only. They do not prove a boot, a service, a GUI or idempotency.

## 2026-11-26 — Terraform plan before the in-place apply (evidence 21)

With the current local state, `terraform plan -detailed-exitcode` exited 2 with exactly:

```text
Plan: 1 to add, 1 to change, 0 to destroy.
```

- Add: `proxmox_virtual_environment_file.agent_dev_seed` (SHA256
  `bc3e7c05fdb39f4c4e6ed7dac59f896afef708a9c4f111349a376493255424ed`).
- In-place change: `proxmox_virtual_environment_vm.agent_dev` — attach the seed as `ide3`,
  remove the legacy `initialization` block, and disable provider `wait_for_ip`. No disk
  change.
- No destroy, no replacement, no secret value in the plan.

At that point the plan was not an apply: no Proxmox resource had been created or changed.
It was applied under approval afterwards as evidence 22.

## 2026-11-26 — Approved apply and first convergence (evidence 22–23)

Evidence 22: the approved apply was exactly `1 to add, 1 to change, 0 to destroy` (seed
ISO add plus one in-place VM change), no destroy and no disk change. A resumed second
in-place convergence also planned `0/1/0`. The new CIDATA seed was consumed on this
existing VM's boot: `cloud-init status` done, schema valid, `qemu-guest-agent` active.
The first Ansible attempt failed at a missing OpenCode destination; that attempt is not a
success.

Evidence 23: added the missing `/opt/opencode-2.4.1` directory. Ansible then reported
`ok=33 changed=12 failed=0`, and the second run `ok=30 changed=0 failed=0`. T3 and OpenCode
versions and the T3 listener were active. Verification then found the root SSH key login
gap.

## 2026-11-26 — Legacy cloud-init drive workaround (evidence 24)

`bpg/proxmox` `0.123.1` cannot delete the pre-existing legacy `ide2` cloud-init drive and
re-imports it on read. `terraform/main.tf` now has `ignore_changes = [description,
initialization]` with a source-commented temporary exception: the `ide3` seed remains
authoritative, the legacy drive is unused, and a fresh rebuild has only `ide3` so the
exception is inert. Terraform plan exit 0 with no changes. No `ide2` removal and no reboot
workaround were performed.

## 2026-11-26 — SSH hardening (evidence 25)

Ansible manages `/etc/ssh/sshd_config.d/00-agent.conf` with `PasswordAuthentication no`,
`KbdInteractiveAuthentication no`, `PermitRootLogin no`. Effective `sshd -T` verified, a
root probe was denied, and the agent key works. Full verify `ok=19 failed=0`; second run
`changed=0`; zero failed units.

## 2026-11-26 — GUI, single kernel, unlocked desktop (evidence 26–29)

Evidence 26: the GUI first failed because the cloud kernel had no QEMU bochs/KMS driver; no
fake screenshot was made. T3 loopback worked and a real Neuralwatt request returned exact
`PROVIDER_OK`. Evidence 27: the standard kernel was installed but GRUB still selected the
cloud kernel, so the GUI remained unproven at that point.

Evidence 28: the playbook preflights the standard kernel (VirtIO, bochs, initramfs),
installs `linux-image-amd64`, and removes only `linux-image-cloud-amd64` plus the actual
installed cloud image package, with no custom GRUB config. One package-triggered reboot.
Run 1 `ok=44 changed=2 failed=0`; run 2 `ok=42 changed=0 failed=0` with no reboot. Running
kernel `6.12.118+deb13-amd64`, single kernel, bochs/dev-dri/seat/Xorg/XFCE active. Real
screenshot `28-xfce-session.png` (1280x800) shows `HOMELAB_GUI_PROOF` and `GUI_INPUT_OK`;
xdotool input and window disappearance after `exit` verified.

Evidence 29: per-user XDG autostart mask `light-locker.desktop` with `Hidden=true` disables
screen locking for the unattended sandbox. LightDM restarted once when changed; the second
run was `changed=0` with no restart, and a fresh session has no light-locker process.
Screenshot `29-xfce-unlocked.png` proves the real desktop and input again. No 10-minute
idle soak was run; that limitation remains.

## Current full verification (evidence 25–29)

Standard kernel only; XFCE/X11 active; no locker process; T3 `0.1.12` on loopback `3773`;
OpenCode `2.4.1` with a provider request returning exact `PROVIDER_OK`; SSH key-only with
no root login; `qemu-guest-agent` active; zero failed units; Terraform plan no changes;
secret scans 0 hits. These corrections were not yet committed at the time of this docs
edit.

## Verification status

| Item | Implemented | Verified |
| --- | --- | --- |
| Terraform image/seed/VM/guards | Yes | Applied in place (22); plan exit 0 (24); no rebuild |
| NoCloud seed (pycdlib, CIDATA) | Yes | Built, reopened and consumed on boot (22) |
| Ansible Debian snapshot, kernel, XFCE, LightDM, OpenCode, T3 | Yes | Converged twice, `changed=0` (23–29) |
| Unified deploy and readiness scripts | Yes | Readiness path used; replace workflow untested |
| Secrets layout, controller lookup, key handling | Yes | `sops filestatus`, key match, secret scans 0 hits |
| cloud-init schema/status on a booted guest | Yes | done + valid (22) |
| qemu-guest-agent active | Yes | Active (22) |
| Ansible first run and second `changed=0` | Yes | `ok=33 changed=12`, then `changed=0` (23); `changed=0` (28) |
| XFCE session, input effect, non-blank screenshot | Yes | Real screenshots 28/29, window-gone proof |
| T3 loopback listener and policy | Yes | `3773` loopback active (23) |
| OpenCode provider-authenticated request | Yes | Exact `PROVIDER_OK` (26) |
| Zero failed services | Yes | 0 failed units (25, 28) |
| Destroy/rebuild drill | Procedure documented | Not performed |

## History — NixOS route abandoned before deployment (evidence 12–19)

Earlier work built a NixOS image route on `nixos-agent-dev-wip`. It was abandoned before
any deployment: builds failed at store-path import and raw-read checks
(`icu4c-78.3`, `nixos-26.11.20261122.619c39f`, `hwdb.bin` and the quarantined image), with
a single targeted repair and retry also failing on a new path. No NixOS image was
published and no NixOS runtime was delivered. That route and its build-route blocker are
not part of the current Ansible design.

## Guards and state

- Proxmox deletion protection defaults to true; Terraform keeps
  `prevent_destroy = true`.
- `tools/deploy-agent-dev.sh` refuses any plan containing deletes or replacements and
  never passes `-replace`; destructive replacement is a separate reviewed workflow.
- State: `terraform/terraform.tfstate` plus backup, mode 0600, Git-ignored. Local backend,
  no locking; concurrent applies are unsafe.
- `secrets/private/` is Git-ignored and is the only copy of the age identity and active
  SSH private key. The user backs it up separately.

## Open follow-ups

- Execute the explicit destroy/rebuild drill through the separately approved three-apply
  protected replacement; full rebuildability is unproven until then.
- Test T3 desktop pairing. No pairing token has been minted.
- Run a real idle soak if screen-lock behaviour under long idling must be proven; none was
  run.
- Consider removing the `initialization` ignore exception once upstream can delete the
  legacy `ide2` drive, or after a rebuild leaves only `ide3`.
- Confirm the Huawei reservation for `192.168.1.211` / `02:ad:de:00:00:64`.
- Remote Terraform backend and locking remain deferred.
- Hardening remains deferred: `PROXMOX_VE_INSECURE=true`, broad token role, provider
  version floors, CI and scanners.
- `secrets/private/` offline backup remains a manual operator duty.

## Evidence

`/tmp/opencode/homelab-proxmox-evidence/` (mode 700):

- `20-ansible-implementation.log` — static checks: pins, SOPS state, key relocation and
  public-key match, snapshot availability, artifact hashes, seed ISO verification,
  inventory, playbook syntax, lint and Terraform checks.
- `21-terraform-ansible-plan.log`, `21-terraform-ansible-plan.txt` — pre-apply plan and
  sanitized plan text: 1 add, 1 in-place change, 0 destroy; no disk change or secret value.
- `22-ansible-deploy.log` — approved apply and readiness: seed consumed, cloud-init
  done/schema valid, guest agent active; first Ansible attempt failed at missing OpenCode
  destination.
- `23-opencode-fix-verify.log` — OpenCode directory fix, `ok=33 changed=12 failed=0` then
  `changed=0`, versions and listener, root SSH gap found.
- `24-cloudinit-readback-workaround.log` — legacy ide2 readback bug and documented
  `ignore_changes` exception; plan exit 0.
- `25-ssh-hardening-verify.log` — sshd drop-in, effective config, root probe denied, key
  login, full verify and idempotency.
- `26-gui-provider.log` — cloud-kernel GUI failure (no fake screenshot), T3 loopback and
  exact `PROVIDER_OK`.
- `27-kernel-gui-verify.log` — standard kernel installed but cloud kernel still selected.
- `28-single-kernel-gui.log`, `28-xfce-session.png` — single kernel, real 1280x800
  screenshot with `HOMELAB_GUI_PROOF`/`GUI_INPUT_OK`, input and window-gone proof.
- `29-unlocked-session.log`, `29-xfce-unlocked.png` — light-locker mask, no locker process,
  real desktop screenshot.
