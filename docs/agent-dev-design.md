# agent-dev design: Debian 13 + Ansible

Status: selected design, implemented and live-verified on branch `ansible-agent-dev`.
The current `agent-dev` VM runs the standard kernel only, XFCE/X11 with observed input and
a real screenshot, T3 and OpenCode, a working provider request and key-only SSH with no
root login. A guarded from-scratch replacement was executed once and the rebuilt guest
passed full acceptance **after one hard Proxmox reset** on its first boot. Three later cold
boots passed, but a genuinely zero-touch rebuild is still unproven. `README.md` holds the
operator runbook and `STATUS.md` holds evidence.

## 1. Goal and shape

`agent-dev` is a disposable graphical sandbox on Proxmox where an agent can build
applications and drive/test their GUIs over SSH. The design keeps three concerns
separate:

1. **Terraform** creates Proxmox infrastructure and owns the VM lifecycle.
2. **Cloud-init** performs a one-time first-boot bootstrap from a NoCloud CIDATA ISO.
3. **Ansible** converges the guest after bootstrap and is the day-2 owner.

There is no NixOS dependency, no provider-generated initialization block, no Proxmox
snippets datastore and no provider SSH connection.

`inventory/agent-dev.json` is the single non-secret source for VMID, name, MAC, address,
gateway and DNS. Terraform decodes it; Ansible uses it directly as its inventory.

## 2. Provisioning flow

```text
tools/deploy-agent-dev.sh
  -> tools/bootstrap-tools.sh        pinned controller tools + seed ISO
  -> terraform plan                  saved to build/agent-dev.tfplan
  -> no changes                      continue
  -> changes, no --apply             print plan and stop for review
  -> changes, --apply (TTY)          apply only the saved non-destructive plan
  -> tools/provision-agent-dev.sh    SSH/cloud-init/schema/qemu-agent readiness
  -> tools/ansible.sh                converge the guest
```

The provider `wait_for_ip` is disabled because it cannot be combined with CIDRs in
`bpg/proxmox` 0.123.1 and because readiness needs more than an IP: SSH, cloud-init
completion, cloud-init schema validation and an active QEMU guest agent. This produces one
apply plus a readiness step, not two provider phases.

This path was executed for the in-place change under approval (evidence 22). A fresh start
is not the same operation: it replaces the protected VM and needs the separate, approved
three-apply workflow with the exact `-replace` target. That exercise was executed once
(evidence 30): unprotect `0/1/0`, replace `1/0/1` (only VM 100), reprotect `0/1/0`, final
plan 0, protection `true`, destroy plan rejected. The first boot then stalled before
cloud-init/SSH and needed one hard reset (evidence 31); acceptance passed after that
(evidence 32). Zero-touch rebuild therefore remains an open caveat.

## 3. Image and NoCloud seed

- **Image**: Debian 13 genericcloud qcow2, version `20261123-2671`, URL and SHA512 pinned
  in Terraform. `proxmox_download_file` verifies the checksum and refuses silent overwrite.
- **Seed**: `tools/make-cloud-init-seed.py` reads `cloud-init/user-data`,
  `meta-data` and `network-config`; substitutes the SSH public key from
  `inventory/agent-dev.pub` for `__SSH_PUBLIC_KEY__`; builds an ISO with project-local
  `pycdlib`, volume ID `CIDATA`; and reopens it to verify the volume ID, Joliet/Rock Ridge
  names and file contents. A SHA256 sidecar and input manifest make regeneration
  idempotent.
- **Upload and attachment**: `proxmox_virtual_environment_file` uploads the ISO over the
  API with its SHA256; the VM attaches it as `ide3`.
- **Bootstrap contents**: `agent` user, passwordless sudo, key-only SSH, `python3`,
  `sudo`, `qemu-guest-agent`, and a MAC-matched static `192.168.1.211/24` configuration
  with gateway `192.168.1.1` and DNS `1.1.1.1`.
- **No competing source**: Terraform defines no `initialization {}` block, so the uploaded
  ISO is the only CIDATA device an operator configures. `bpg/proxmox` `0.123.1` cannot
  delete the pre-existing legacy `ide2` cloud-init drive and re-imports it on read, so
  `ignore_changes = [description, initialization]` is a source-commented temporary
  exception. The legacy drive is retained but unused, and a fresh rebuild has only `ide3`,
  where the exception is inert. That was confirmed on the executed rebuild, which had
  `ide3` only and no `ide2` (evidence 30).

`replace_triggered_by` ties replacement to a changed image download, preventing an image
change from becoming a silent in-place disk swap. The seed is intentionally not a
replacement trigger: cloud-init is bootstrap-only, so rebuilding the ISO must not replace
the VM.

## 4. Controller toolchain and ownership

The Ansible controller runs on the desktop:

- `uv` project with `ansible/uv.lock`: `ansible-core` `2.21.6`, `pycdlib` `1.22.0`.
- `community.sops` `2.5.1` in `.tools/ansible/collections`.
- Project-local SOPS `3.13.3` in `.tools/bin`, SHA256-pinned.
- Dev checks: `ansible-lint` `26.11.1`, `yamllint` `1.38.0`, `shellcheck-py` `0.11.0.1`.
- Terraform `1.17.2`; provider `bpg/proxmox` `0.123.1`.

Nothing is installed system-wide, and the guest needs only Python and SSH. `tools/ansible.sh`
sets `UV_PROJECT_ENVIRONMENT`, `ANSIBLE_CONFIG`, `ANSIBLE_COLLECTIONS_PATH` and
`SOPS_AGE_KEY_FILE`, then runs `uv run --project ansible --locked ansible-playbook`.

Ansible owns the Debian package archive pin, XFCE/LightDM, OpenCode, T3, systemd units,
configuration files and the delivered credential. It does not create or destroy
infrastructure.

## 5. Guest configuration

- Debian trixie packages come from snapshot.debian.org at timestamp `20261124T000000Z`
  through a deb822 sources template; backports and the default sources list are removed.
- Kernel: the standard Debian kernel only. The cloud kernel lacks a DRM/KMS driver for
  the QEMU stdvga device, so the seat never becomes graphical. Ansible preflights
  VirtIO/bochs/initramfs, installs `linux-image-amd64`, removes the cloud kernel packages,
  and reboots once. Running `6.12.118+deb13-amd64`; no custom GRUB pinning.
- Desktop: XFCE on X11, LightDM autologin of `agent` (`autologin-session=xfce`), with
  `xdotool`, `maim`, `xclip` and `firefox-esr`. Autologin without a screen locker is
  intentional for a disposable unattended sandbox: the per-user
  `~/.config/autostart/light-locker.desktop` mask has `Hidden=true` and no locker process
  runs in a fresh session.
- SSH: `/etc/ssh/sshd_config.d/00-agent.conf` sets `PasswordAuthentication no`,
  `KbdInteractiveAuthentication no` and `PermitRootLogin no`; effective `sshd -T` is
  verified and root login is denied.
- OpenCode `2.4.1` is installed from the pinned npm platform artifact after SHA512
  verification.
- T3 `0.1.12` is installed from the pinned standalone tarball after SHA256 verification.
- T3 runs as `t3code.service` under `agent`, `T3CODE_HOME=/home/agent/.t3`, listening only
  on `127.0.0.1:3773`, with `OPENCODE_CONFIG=/etc/opencode/opencode.json` and
  `/etc/t3code/policy.json`.
- OpenCode config selects provider `neuralwatt`, model `mimo-v2.6-pro`, and reads the API
  key from `{file:/home/agent/.config/opencode/neuralwatt.key}`.
- No KDE/Plasma, VNC, RDP or Xvfb route is part of this design.

## 6. Secrets

- One tracked ciphertext: `secrets/secrets.json`, flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE` and `NEURALWATT_API_KEY`.
- One private age identity: Git-ignored `secrets/private/age-key.txt`, mode 0600.
- One public recipient in `.sops.yaml`.
- The active SSH private key is Git-ignored `secrets/private/agent-dev_ed25519`; the public
  key is committed in `inventory/agent-dev.pub`.
- The deprecated `secrets/private/legacy/` directory was deleted after verification.

Decryption is controller-only. `tools/with-secrets.sh` passes decrypted values to Terraform
through the process environment; it never prints them. Ansible uses the `community.sops`
lookup with `from_json`, asserts a non-empty key, and copies only `NEURALWATT_API_KEY` over
SSH to `/home/agent/.config/opencode/neuralwatt.key` (owner `agent`, mode 0600, no trailing
newline, `no_log`). The age key, full JSON and Proxmox credentials never reach the guest.

Back up `secrets/private/` offline. It is the only recovery root and is not in Git.

## 7. Safety boundary

- `tools/deploy-agent-dev.sh --apply` requires a TTY and applies only the saved plan.
- The wrapper inspects the plan and refuses it if any resource is deleted or replaced; it
  never passes `-replace`.
- Proxmox protection and `prevent_destroy` remain enabled. A destructive replacement is a
  separate, explicitly reviewed three-apply workflow and is not part of the unified script.
- A plan is not an apply. Pressing `--apply` is the user review checkpoint. One
  non-destructive in-place apply occurred under approval (evidence 22), and one reviewed
  three-apply replacement with guards restored occurred later (evidence 30). The final plan
  was exit 0, protection was `true`, and a `plan -destroy` was rejected. No further
  replacement is authorized by this document.
- State is local and Git-ignored; concurrent applies are unsafe.

## 8. Verification and acceptance

Evidence 20 covers static checks: pins, SOPS state, key handling, snapshot availability,
artifact hashes, seed construction/verification, inventory parsing, playbook syntax/lint,
shell checks and Python compilation. Evidence 21 recorded the pre-apply plan of `1 to add,
1 to change, 0 to destroy`.

The guest is live-verified across evidence 22–29 and the rebuilt guest across 30–34:

1. cloud-init status `done`, schema valid, seed consumed on boot.
2. `qemu-guest-agent` active.
3. Ansible converged twice with `changed=0` on the second run.
4. XFCE session active as `agent` through LightDM autologin on the standard kernel.
5. Synthesized input observed and a real 1280x800 screenshot captured; the window
   disappears after `exit`.
6. T3 loopback-only listener on `127.0.0.1:3773` and managed policy/config present.
7. A real OpenCode request returned exact `PROVIDER_OK`.
8. Zero failed services.
9. Terraform plan exit 0, protection `true`, and secret scans 0 hits.

Rebuild-specific results (evidence 30–34): three guarded applies succeeded (`0/1/0`,
`1/0/1` for only VM 100, `0/1/0`); fresh VM had `ide3` only; the first boot stalled before
cloud-init/SSH and required one hard reset; post-reset Ansible was `ok=54 changed=33
failed=0` then `ok=46 changed=0 failed=0`; `verify.yml` was `ok=19 changed=0 failed=0`;
`verify-gui.yml` was `ok=31 changed=3 failed=0` with a real screenshot; the provider check
returned `PROVIDER_OK`; final plan 0; host logs were idle with no storage fault; 3/3 later
cold boots passed (~12–13 s).

Still open: a **zero-touch** first boot. The executed rebuild needed a reset, and that
intermittent stall is not fixed; the user stopped further rebuild testing. T3 desktop
pairing is untested and no pairing token has been minted; no 10-minute idle soak was run.

## 9. Rejected alternatives

- **NixOS image route**: abandoned before deployment after intermittent desktop read/hash
  failures (evidence 12–19); no image or runtime was delivered. Not a current dependency.
- **Provider cloud-init / `initialization {}`**: rejected because it creates a competing
  CIDATA device and hides bootstrap inputs inside Terraform.
- **Proxmox snippets + provider SSH**: rejected in favour of an API-only uploaded seed;
  no host root SSH or snippet datastore is required.
- **Two provider apply phases with `wait_for_ip`**: rejected; readiness is scripted and
  stronger.
- **KDE/VNC/RDP**: rejected in favour of a standard XFCE/X11 session reachable over SSH.
