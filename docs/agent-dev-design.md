# agent-dev design: Debian 13 + Ansible

Status: selected design, implemented, functionally verified, and **deployed** on branch
`ansible-agent-dev`. On 2026-12-09 a user-approved guided run created the three resources
and the guest came up unattended: cloud-init `done`, valid schema and an active
`qemu-guest-agent` with no reset. Ansible was `ok=54 changed=33 failed=0` then
`ok=46 changed=0 failed=0` with an unchanged boot ID; core and GUI verification passed
with a real 1280x800 screenshot showing observed input; a bounded provider request
returned `PROVIDER_OK`; the final plan is `No changes` with `protection = true`
(evidence 38–44).

Earlier the same design had been verified, replaced once under guard and fully torn down
at the user's request (evidence 22–36); 2026-12-09 rebuilt it from that empty state. The
2026-11-26 first-boot stall therefore stays a historical, never root-caused caveat rather
than a current blocker. `README.md` section 4 is the empty-state rebuild runbook and
`STATUS.md` holds the dated evidence.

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
  -> preflight                       terraform/uv/sops on PATH + synced uv environment
  -> seed ISO                        regenerate and verify with the locked uv Python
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

This path was executed for the in-place change under approval (evidence 22) and for the
2026-12-09 guided create from the empty state: saved plan of exactly `3 to add, 0 to
change, 0 to destroy`, `3 added, 0 changed, 0 destroyed`, then readiness and Ansible
(evidence 38–41). That is ordinary creation, not the destructive replacement workflow.
`--replace-host-key` was used once because the new VM minted a new host key.

A replacement is not the same operation: it destroys the protected VM and needs the
separate, approved three-apply workflow with the exact `-replace` target. That exercise
was executed once (evidence 30): unprotect `0/1/0`, replace `1/0/1` (only VM 100),
reprotect `0/1/0`, final plan 0, protection `true`, destroy plan rejected. That earlier
first boot stalled before cloud-init/SSH and needed one hard reset (evidence 31);
acceptance passed after that (evidence 32), and the stall was never root-caused.

The user then approved deleting the entire stack (evidence 35–36): `8e1745d` unprotect
`0/1/0`, `6baec71` allow destroy `0/0/3` for exactly VM 100+disk, seed ISO and cached
image, and `b260dda` restore both guards in code only with no final apply. State became
empty (`resources=[]`, serial 23) and a read-only API check proved every volume absent.
On 2026-12-09 the approved save-and-apply ran from that state and produced the current
three resources; the plan is now `No changes` and `protection = true` (evidence 44).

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
- User-installed `PATH` applications: Terraform `1.17.2` (provider `bpg/proxmox`
  `0.123.1`), uv `0.13.9`, SOPS `3.13.3`.
- Dev checks: `ansible-lint` `26.11.1`, `yamllint` `1.38.0`, `shellcheck-py` `0.11.0.1`.
- No Ansible collection dependency, repo-local SOPS binary or repo-local tool tree.

The project installs nothing system-wide; Terraform, uv and SOPS are the user's own
`PATH` applications, and the guest needs only Python and SSH. Python and Ansible
dependencies are synced explicitly with `uv sync --project ansible --locked`
into the standard `ansible/.venv`. `tools/ansible.sh` sets `ANSIBLE_CONFIG` only, then
runs `tools/with-secrets.sh uv run --project ansible --locked --no-sync ansible-playbook`.
Thus SOPS decrypts on the desktop into the controller process environment, the playbook
reads only `NEURALWATT_API_KEY`, and a missing environment fails with a sync hint instead
of downloading anything.

Ansible owns the Debian package archive pin, XFCE/LightDM, OpenCode, T3, the pinned
Connect relay, systemd units, configuration files and the delivered credential. It does not
create or destroy infrastructure.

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
- T3 Connect is enabled by that same policy (`limits.connect: true`,
  `clients` includes `remote`). The relay is Cloudflare `cloudflared` `2026.10.4`,
  pinned by URL and SHA256
  (`ae5e8add7884b0531d66bbca4570d1de491ff6da51e4ebe7eb160cdf241d9e42`) and installed by
  Ansible at `/home/agent/.t3/tools/cloudflared/2026.10.4/linux-x64/cloudflared`,
  because that is the managed path T3 `0.1.12` resolves and spawns with
  `--no-autoupdate`. There is no separate relay unit, no relay binary on `PATH` and no
  `t3 up`/`t3 service install`; `t3code.service` owns the lifecycle.
- Connect enrollment is deliberately not automated: one `t3 connect link --headless`
  run, operator approval of the printed URL/code, then
  `sudo -n systemctl restart t3code` so the server reconciles the desired link on
  startup (~30 s). It is an account identity, not configuration, and it is one-time per
  fresh disk; `/home/agent/.t3/userdata` survives ordinary reboots.
- OpenCode config selects provider `neuralwatt`, model `mimo-v2.6-pro`, and reads the API
  key from `{file:/home/agent/.config/opencode/neuralwatt.key}`.
- The user OpenCode configuration includes global `AGENTS.md` and exactly nine custom
  agents (`ask`, `build`, `explore`, `general`, `plan`, `reviewer`, `summary`, `title`,
  `worker`) copied from the active desktop definitions, not backups. Ansible exclusively
  manages the directory, removes unmanaged visible or hidden entries, and verifies exact
  SHA256 content with trailing newlines preserved. This is configuration only: desktop
  MCP servers, legacy `tools.yaml`, session databases and Connect identity stay out.
- No KDE/Plasma, VNC, RDP or Xvfb route is part of this design.

## 6. Secrets

- One tracked ciphertext: `secrets/secrets.json`, flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE` and `NEURALWATT_API_KEY`.
- One private age identity: Git-ignored `secrets/private/age-key.txt`, mode 0600.
- One public recipient in `.sops.yaml`.
- The active SSH private key is Git-ignored `secrets/private/agent-dev_ed25519`; the public
  key is committed in `inventory/agent-dev.pub`.
- The deprecated `secrets/private/legacy/` directory was deleted after verification.

Decryption is controller-only. `tools/with-secrets.sh` requires SOPS on `PATH` and passes
decrypted values to Terraform and Ansible through the process environment; it never prints
them. Ansible uses the built-in `env` lookup for exactly one value, asserts it is non-empty,
and copies only `NEURALWATT_API_KEY` over SSH to
`/home/agent/.config/opencode/neuralwatt.key` (owner `agent`, mode 0600, no trailing
newline, `no_log`). The age key, full JSON and Proxmox credentials never reach the guest.
Ansible needs no SOPS collection and the repository holds no controller SOPS binary.

Back up `secrets/private/` offline. It is the only recovery root and is not in Git.

## 7. Safety boundary

- `tools/deploy-agent-dev.sh --apply` requires a TTY and applies only the saved plan.
- The wrapper inspects the plan and refuses it if any resource is deleted or replaced; it
  never passes `-replace`.
- Proxmox protection and `prevent_destroy` remain enabled. A destructive replacement is a
  separate, explicitly reviewed three-apply workflow and is not part of the unified script.
- A plan is not an apply. Pressing `--apply` is the user review checkpoint. One
  non-destructive in-place apply occurred under approval (evidence 22), one reviewed
  three-apply replacement with guards restored occurred later (evidence 30), one
  user-approved three-apply teardown with guards restored in code followed (evidence 36),
  and one user-approved guided create/apply/verify run redeployed the stack on 2026-12-09
  (evidence 38–44). The three resources exist now and are protected; no further replacement
  or destruction is authorized by this document. `README.md` section 4 remains the
  empty-state procedure, not a step to repeat against the live state.
- State is local and Git-ignored; concurrent applies are unsafe. It currently holds the
  three deployed resources (serial 27, evidence 44) and remains a **backup requirement**:
  a lost state file would orphan the protected VM.

## 8. Verification and acceptance

Evidence 20 covers static checks: pins, SOPS state, key handling, snapshot availability,
artifact hashes, seed construction/verification, inventory parsing, playbook syntax/lint,
shell checks and Python compilation. Evidence 21 recorded the pre-apply plan of `1 to add,
1 to change, 0 to destroy`. Evidence 37 covers the controller-dependency refactor: no
bootstrap/downloader, no repo-local controller tree, no Ansible SOPS collection,
`PATH`-supplied SOPS, the locked `--no-sync` uv wrappers, and a non-executing plan of
exactly `3 to add, 0 to change, 0 to destroy`.

The guest was live-verified across evidence 22–29, the rebuilt guest across 30–34, and the
current guest on 2026-12-09 across 40–43. The 2026-12-09 guided run is the live proof; the
earlier results document the same behaviour before the teardown and redeploy.

1. cloud-init status `done`, schema valid, seed consumed on boot (evidence 40).
2. `qemu-guest-agent` active (evidence 40).
3. Ansible converged twice with `changed=0` on the second run (evidence 41).
4. XFCE session active as `agent` through LightDM autologin on the standard kernel
   (evidence 42).
5. Synthesized input observed and a real 1280x800 screenshot captured; the window
   disappears after `exit` (evidence 42, `42-xfce-guided.png`).
6. T3 loopback-only listener on `127.0.0.1:3773`, managed policy/config present, and the
   pinned `cloudflared` relay reported `available` / `managed` / `2026.10.4` with
   `linked=true` and `reachability=reachable` on the enrolled guest (evidence 42, 47,
   50–52).
7. A real OpenCode request returned exact `PROVIDER_OK` (evidence 43).
8. Zero failed services (evidence 42).
9. Terraform plan exit 0, protection `true`, and secret scans 0 hits (evidence 44).
10. The custom OpenCode agent pack has a genuine failing precondition (54), followed by
    `ok=53 changed=5` then `ok=52 changed=0`, exact content verification at
    `ok=33 changed=0`, and a real `--agent ask` request returning `AGENT_CONFIG_OK`
    (55–58). Only T3 restarted; no VM reboot or data loss occurred.

Rebuild-specific results (evidence 30–34): three guarded applies succeeded (`0/1/0`,
`1/0/1` for only VM 100, `0/1/0`); the fresh VM had `ide3` only; that first boot stalled
before cloud-init/SSH and required one hard reset; post-reset Ansible was `ok=54
changed=33 failed=0` then `ok=46 changed=0 failed=0`; `verify.yml` was `ok=19 changed=0
failed=0`; `verify-gui.yml` was `ok=31 changed=3 failed=0` with a real screenshot; the
provider check returned `PROVIDER_OK`; final plan 0; host logs were idle with no storage
fault; 3/3 later cold boots passed (~12–13 s).

Teardown and redeploy results (evidence 35–36, 38–44): three guarded applies
(`0/1/0`, `0/0/3`, guards restored in code only) left an empty state; the user-approved
2026-12-09 run then applied exactly `3 added, 0 changed, 0 destroyed`, booted unattended,
converged (`ok=54 changed=33`, then `ok=46 changed=0`), passed core `ok=19 changed=0` and
GUI `ok=31 changed=2`, returned `PROVIDER_OK`, and finished with a `No changes` plan and
`protection = true`.

Still open: the 2026-11-26 first-boot stall was never root-caused, although it did not
recur on 2026-12-09. If SSH times out on a future boot, stop and diagnose from the console
and evidence instead of re-applying. T3 Connect is server-side proven (`linked=true`,
reachable, pinned relay as a child of `t3code.service`, evidence 47, 50–52) but a real
second-client UI session has not been driven by the agent, and a rebuilt VM disk needs one
fresh OAuth enrollment because no Connect identity is backed up. No 10-minute idle soak was
run; the local Terraform state still needs a backup.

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
