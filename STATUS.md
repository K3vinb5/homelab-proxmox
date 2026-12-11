# STATUS

Last executed: 2026-12-11 (evidence 54–61). Branch `master` after PR #1 merged `ansible-agent-dev`.
Machine: desktop → Proxmox VE 9.2.41 `pve` at `https://192.168.1.210:8006/`.

Current target: one Debian 13 `agent-dev` guest managed by Terraform for infrastructure,
an API-only NoCloud seed for first boot, and Ansible for packages, files and services.
OpenCode `2.4.1` and T3 `0.1.12` are required default tools; XFCE on X11 is the mandatory
graphical sandbox; SOPS + age is the single secret source.

**The stack is deployed right now.** On 2026-12-09 a user-approved guided first run
created exactly the three resources from the empty state, the first boot reached SSH and
cloud-init with **no reset**, Ansible converged and became idempotent, both verification
playbooks passed with a real GUI screenshot, a bounded provider request returned exact
`PROVIDER_OK`, and the final plan is `No changes` with `protection = true` (evidence
38–44). See the dated section below for the counts.

The code had been functionally verified earlier (evidence 22–34), then fully torn down at
the user's request (35–36), and redeployed from that empty state on 2026-12-09. The
2026-11-26 first-boot stall remains historical: it did **not** recur on 2026-12-09, but
it was never root-caused, so a fresh boot can still fail and must be diagnosed rather
than retried blindly.

## 2026-12-11 — Custom OpenCode agent pack (evidence 54–58)

Ansible now installs the nine active custom agent definitions from the desktop (`ask`,
`build`, `explore`, `general`, `plan`, `reviewer`, `summary`, `title`, `worker`) plus the
global `AGENTS.md`. No backups, legacy `tools.yaml`, desktop MCP paths or credentials were
copied. The `agents/` directory is wholly managed, including hidden entries; unmanaged
entries are removed declaratively. Verification compares exact directory contents,
SHA256 with trailing newlines preserved, ownership and modes.

- **Precondition (54):** `verify.yml` correctly failed because
  `/home/agent/.config/opencode/agents` did not exist: `ok=17 changed=0 failed=1`.
- **Apply (55):** `tools/ansible.sh` returned `ok=53 changed=5 failed=0`: one
  pre-existing `/etc/apt/sources.list` drift cleanup, the new directory, global
  instructions, the nine-file agent task, and one T3 restart. No unmanaged agent entries
  existed, no VM reboot occurred, and no user data was removed.
- **Idempotency (56):** the same command returned `ok=52 changed=0 failed=0`.
- **Verification (57):** `verify.yml` returned `ok=33 changed=0 failed=0`, proving the
  exact nine-file set and byte-for-byte content. Independent visible reviews returned
  FAIL on path/newline/hidden-entry defects; all were corrected before the final PASS.
- **Runtime (58):** a real `--agent ask --model neuralwatt/deepseek-v4.1-flash#high`
  request printed `> ask · deepseek-v4.1-flash` and exactly `AGENT_CONFIG_OK`, exit 0.
- **Final formatting (59–61):** `git diff --cached --check` rejected a blank line at
  EOF in `general.md`; after removing only that extra blank line, the final source was
  reconverged (`changed=2`: file plus T3 restart), the next run returned `changed=0`,
  and exact verification again returned `ok=33 changed=0 failed=0`.

## 2026-12-09 — T3 Connect enabled with a pinned relay (evidence 47, 49–52)

The managed policy now allows remote access (`limits.connect: true`,
`clients: ["desktop", "local-browser", "remote"]`), and Ansible installs the Cloudflare
relay that T3 `0.1.12` expects. Live result: the account is linked, the tunnel reports
reachable, and `cloudflared` runs as a child of the existing `t3code.service`.

- **Policy (47):** the reviewed policy was applied through Ansible; a second converge
  reported `changed=0`, `t3 policy show` reported fingerprint `968a99198e52`, and the
  pre-link `verify.yml` passed with `service.installed=false` and `lan.enabled=false`.
- **Relay pins (49–50):** `cloudflared` `2026.10.4` from
  `https://github.com/cloudflare/cloudflared/releases/download/2026.10.4/cloudflared-linux-amd64`,
  SHA256 `ae5e8add7884b0531d66bbca4570d1de491ff6da51e4ebe7eb160cdf241d9e42`, installed at
  `/home/agent/.t3/tools/cloudflared/2026.10.4/linux-x64/cloudflared` (mode `0755`,
  `agent:agent`). The pinned artifact was verified on the controller first; the guest
  install was `ok=49 changed=3` (relay directory, relay binary, one `Restart t3code`)
  followed by `ok=48 changed=0 failed=0`, and the second run produced no refetch and no
  second restart. No `.lock` file, no `PATH` link and no relay unit exist.
- **Enrollment (51):** `t3 connect link --headless` completed exit 0 after the operator
  approved the printed URL/code with the Google-backed T3 account; the single-use capture
  was read once, not logged, and shredded. Then `sudo -n systemctl restart t3code`
  (the only restart) and read-only checks: `verify.yml` `ok=27 changed=0 failed=0`,
  `connect.enabled=true`, `service.installed=false`, `lan.enabled=false`, one loopback
  listener `127.0.0.1:3773`, and `relayClient` available / managed / `2026.10.4` at the
  exact managed path.
- **Timing (51–52):** the first post-restart status read at 17:08:37 and a recheck at
  17:08:55 both said `linked=false`/`not_linked`; the journal shows
  `T3 Connect desired link reconciled on startup` at 17:08:58, four
  `Relay client tunnel connection registered` lines, and `T3 Connect is reachable from
  other devices. Tunnel connected · 4 connections · QUIC` at 17:09:03. Reconciliation
  took ~30 s, so the early reading was a timing artifact, **not** a permanent failure.
  Current state: `authenticated=true`, `linked=true`, `reachability=reachable`, MainPID
  19470 → relay child 19843 with `--no-autoupdate`, runtime PID in
  `userdata/server-runtime.json` matching MainPID.
- **Unchanged:** SSH over the LAN is still how Ansible and the operator connect; no
  router forwarding, no `t3 up`, no `t3 service install`, no second service, LAN access
  still disabled, and no Terraform, unit or secret change in this step.
- **Limitation:** a real second-client UI session (T3 Code desktop or `app.t3.codes`
  selecting `agent-dev`) has not been exercised by the agent. A rebuilt VM disk needs one
  fresh OAuth enrollment; ordinary reboots keep `/home/agent/.t3/userdata` and reconnect.
  The user accepted that no Connect identity is backed up.

## 2026-12-09 — User-approved guided deployment (evidence 38–44)

One guided first run from the empty state, with no manual reset, no second apply and no
guard edit:

- **Plan (38):** `tools/terraform plan -input=false -out=../build/agent-dev.tfplan`
  exited 2 with exactly `3 to add, 0 to change, 0 to destroy`; saved plan and a
  sanitized text copy are kept.
- **Apply (39):** `tools/terraform apply -input=false ../build/agent-dev.tfplan` →
  `Apply complete! Resources: 3 added, 0 changed, 0 destroyed.` VM 100, seed ISO
  `agent-dev-seed-de86dae0cd4089a3.iso`, image
  `debian-13-genericcloud-amd64-20261123-2671.qcow2`.
- **First provision (40):** `tools/provision-agent-dev.sh --replace-host-key` exited 0
  in ~4 minutes: SSH reachable, cloud-init `status: done`,
  `Valid schema /var/lib/cloud/instance/user-data.txt`, `qemu-guest-agent: active`.
  First Ansible run `ok=54 changed=33 unreachable=0 failed=0 skipped=0`; the conditional
  "Reboot once when the standard kernel install or the cloud kernel removal changed" task
  fired, and the post-reboot single-kernel/driver checks passed. No reset was needed.
- **Second Ansible (41):** `ok=46 changed=0 unreachable=0 failed=0 skipped=5`; the reboot
  task was skipped and `boot_id` was `f2b222d6-4a3f-4bab-95fc-b57c3ecde8f6` before and
  after (uptime 2361 s → 2392 s), running kernel `6.12.118+deb13-amd64` unchanged.
- **Core verification (42):** exit 0, `ok=19 changed=0 failed=0`. OpenCode `2.4.1`, T3
  `0.1.12`; T3 listening only on `127.0.0.1:3773`; key-only SSH asserted; graphical
  default target; managed file modes and the guard-keyed credential indirection asserted;
  eth0 `192.168.1.211/24`.
- **GUI verification (42):** exit 0, `ok=31 changed=2 failed=0`. Real 1280x800 screenshot
  `42-xfce-guided.png` (mode 0600) shows the XFCE desktop and the `HOMELAB_GUI_PROOF`
  terminal with typed `printf 'GUI_INPUT_OK\n'` and printed `GUI_INPUT_OK`; window
  `20971523` was present before input and gone after `exit`.
- **Provider check (43):** exit 0; stdout exactly `PROVIDER_OK`; stderr only
  `> build · mimo-v2.6-pro`.
- **Final plan and state (44):** `tools/terraform plan -detailed-exitcode -input=false`
  exit 0 with `No changes. Your infrastructure matches the configuration.`;
  `tools/terraform state list` returns exactly the three resources; VM `protection =
  true`, `on_boot = true`, `started = true`; state serial 27. Secret scans of all
  captured evidence found 0 matches.

## 2026-12-09 — Controller dependencies moved to user-installed PATH apps (evidence 37)

The repository no longer owns a controller toolchain. The old controller bootstrap script
and the old collection requirements file were deleted. Terraform `1.17.2`, uv (tested
`0.13.9`; this host ran `0.13.12`) and SOPS `3.13.3` are user-installed `PATH`
applications. Python and Ansible dependencies stay locked in `ansible/uv.lock` and are
synced explicitly with `uv sync --project ansible --locked`; every wrapper runs
`uv run --project ansible --locked --no-sync`. `tools/with-secrets.sh` requires `sops` on
`PATH`; `tools/ansible.sh` reuses it, and the playbook reads only `NEURALWATT_API_KEY`
through the built-in `env` lookup with `no_log`.

Checks (read-only or non-executing; no apply, no guest, no sudo, no system install):

- `uv lock --check` clean (33 packages); `uv sync --locked` installed 32 packages;
  `--no-sync` import: Python `3.12.16`, `ansible-core` `2.21.6`, `pycdlib` `1.22.0`.
- `bash -n` and `shellcheck` pass on all five tools scripts.
- `sops filestatus` → `{"encrypted":true}`; the `sops exec-env` presence assertion showed
  all four variable names non-empty without printing values, using SOPS supplied on
  `PATH`.
- Seed ISO regenerated, reopened and verified; SHA256 `de86dae0cd4089a3…` and
  `sha256sum -c` OK.
- All 3 playbooks pass `--syntax-check`; `ansible-lint` reported 0 failures/warnings;
  `yamllint` reported 0. Both still pass after the generated collection tree was removed.
- `terraform fmt -check` and `validate` pass; the non-executing plan exits 2 with exactly
  `3 to add, 0 to change, 0 to destroy`.
- `tools/deploy-agent-dev.sh` without `--apply` regenerated/verified the seed, saved a
  0600 plan containing exactly the 3 creates, printed it, and stopped. No download or
  install occurred.
- The legacy repo-local controller directory was inventoried (388 MB: public downloads,
  uv cache, generated venv, generated collection and the SOPS binary). It contained no
  secret filenames and no age-identity or Proxmox-token content; the only private-key
  marker hits were constant strings in the `cryptography` library source. It was removed
  after the checks, along with the generated collection tree. The SOPS binary was used
  from `/tmp` as a `PATH` stand-in for these tests and then deleted; SOPS is intentionally
  **not installed on this host**, so the user must install it before the workflow runs.
- Tracked-tree grep finds no bootstrap/controller-download, repo-local tool path,
  requirements-file or SOPS-collection references; `git diff --check` is clean.

No deployment, apply, guest change or system package install was performed.

## 2026-11-26 — Static implementation checks pass (evidence 20)

Twenty checks passed, with no Proxmox change and no secret value printed:

- Branch `ansible-agent-dev`; `git diff HEAD --check` clean.
- Tool pins read from `ansible/uv.lock`: `ansible-core` `2.21.6`, `ansible-lint`
  `26.11.1`, `yamllint` `1.38.0`, `pycdlib` `1.22.0`, `shellcheck-py` `0.11.0.1`;
  the then-installed SOPS collection pin (retired in evidence 37) and local
  `sops 3.13.3`.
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

## 2026-11-26 — Guarded from-scratch replacement (evidence 30)

Baseline `tools/terraform plan -detailed-exitcode -input=false` exited 0 (no changes).
The replacement used the three local guard commits:

- Phase A, commit `100678d` "Prepare agent-dev replacement": `vm_protection_enabled`
  default `true` → `false`, `prevent_destroy` left `true`. Saved plan and apply:
  `0 to add, 1 to change, 0 to destroy`, VM protection only.
- Phase B, commit `c648fd1` "Allow reviewed agent-dev replacement": `prevent_destroy`
  `true` → `false`. Plan built with the exact
  `-replace=proxmox_virtual_environment_vm.agent_dev`; summary `1 to add, 0 to change,
  1 to destroy`, only VM 100, image and seed no-ops. Apply: `1 added, 0 changed,
  1 destroyed`. The old disk was destroyed and recreated.
- Phase C, commit `a82f626` "Restore agent-dev deletion guards": both restored to
  `true`. Apply: `0 to add, 1 to change, 0 to destroy`. Final plan exited 0
  (no changes), live/state protection `true`, and a non-executing
  `tools/terraform plan -destroy` was rejected by `prevent_destroy`.

Fresh-boot result: `tools/provision-agent-dev.sh --replace-host-key` failed after the
900 s SSH wait. VM 100 was running, `ide3` was the only seed device (`ide2` absent),
ICMP to `192.168.1.211` worked and NIC counters moved, but TCP/22 was refused,
`qemu-guest-agent` was not running, and cloud-init never reached `done`. The VGA
console appeared frozen at ~3.6 s. This is the first-boot stall, not a Terraform
replacement failure.

## 2026-11-26 — One diagnostic hard reset (evidence 31)

No config, Terraform, GRUB or serial-device change was made. ACPI shutdown timed out
(stalled userspace); one `POST /nodes/pve/qemu/100/status/reset` at 04:39:24Z was
issued. Boot -1's journal showed early parallel services starting and journald
stopping at ~04:16:38 while the kernel still answered ICMP; boot 0 came up healthy,
SSH active at ~2.96 s and cloud-init `done` at 32.662 s. The apparent VGA freeze was
partly console routing to a non-existent `ttyS0` (getty/AppArmor output hidden), but
boot -1 was genuinely stalled. No deterministic configuration error was proven. An
`aio = "native"` candidate was recorded but **not applied**.

## 2026-11-26 — Post-reset fresh acceptance (evidence 32)

This run is **not** a zero-touch rebuild: the hard reset above was required first.

- `tools/provision-agent-dev.sh`: exit 0; cloud-init `done`, schema valid,
  `qemu-guest-agent: active`.
- First Ansible run: `ok=54 changed=33 unreachable=0 failed=0`; one expected
  package-triggered kernel reboot to `6.12.118+deb13-amd64`.
- Second Ansible run: `ok=46 changed=0 unreachable=0 failed=0`; same `boot_id`, no
  second reboot.
- `verify.yml`: exit 0, `ok=19 changed=0 failed=0`; standard kernel only, key-only
  SSH, LightDM/T3/guest agent active, T3 loopback `127.0.0.1:3773`, zero failed
  units, `ide3` only, protection `1`.
- `verify-gui.yml`: exit 0, `ok=31 changed=3 failed=0`. Real 1280x800 screenshot
  `32-xfce-rebuilt.png` shows the XFCE desktop, `HOMELAB_GUI_PROOF` and typed
  `GUI_INPUT_OK`; the window disappeared after `exit`.
- OpenCode provider request: bounded `timeout 180`, exact `PROVIDER_OK`.
- Final `tools/terraform plan -detailed-exitcode -input=false`: exit 0 (no changes);
  state and live protection `true`.

## 2026-11-26 — Host diagnostics during the stall (evidence 33)

Read-only Proxmox API and host logs from the stall window showed no host-side storage
fault: the earlier boot sequence completed, `qmcreate`/`resize`/`qmstart` all
returned `TASK OK`, and the 04:19–04:38 stall interval had host iowait ~0 and loadavg
0. No NVMe/blk/dm/LVM/ext4 error, hung task or Oops appeared. `local-lvm` was active
(8.29 GB used of 1.88 TB) and NVMe SMART reported `PASSED` (2% used). QEMU guest-agent
pings timed out and the process PID was unchanged after the reset. The evidence points
to a guest-side early-userspace/I-O stall, not host storage failure; no AIO change is
justified by this data.

## 2026-11-26 — Cold-boot check (evidence 34)

Three ACPI shutdown → cold start cycles, never a reset: SSH ready at 12253, 12190 and
12365 ms; cloud-init `done` at 12719, 12658 and 12803 ms; a new `boot_id` each time,
standard kernel only, zero failed units. Recurrence: none. This does **not** resolve or
excuse the first-boot failure, and the user stopped further rebuild testing.

## 2026-11-26 — Approved full infrastructure teardown (evidence 35–36)

Baseline `d447e3d`. Scope was the user-approved deletion of exactly three resources:
VM 100 with its disk, the NoCloud seed ISO, and the cached Debian 13 image. No host,
network, authentication, secret or tool change was made. Three phase commits were used,
and every phase applied only a saved, inspected plan:

- Phase A, `8e1745d` "Prepare infrastructure teardown": `vm_protection_enabled` default
  `true` → `false`, `prevent_destroy` still `true`. Plan and apply
  `0 to add, 1 to change, 0 to destroy` — VM protection `true → false` only.
- Phase B, `6baec71` "Allow approved infrastructure teardown": `prevent_destroy`
  `true` → `false` (the only change). Saved destroy plan: exactly
  `0 to add, 0 to change, 3 to destroy`, at the same three addresses as the evidence 35
  plan — `proxmox_virtual_environment_vm.agent_dev` (`id=100`),
  `proxmox_virtual_environment_file.agent_dev_seed`
  (`local:iso/agent-dev-seed-bc3e7c05fdb39f4c.iso`) and
  `proxmox_download_file.debian_13_genericcloud`
  (`local:import/debian-13-genericcloud-amd64-20261123-2671.qcow2`). Apply:
  `0 added, 0 changed, 3 destroyed`.
- Phase C, `b260dda` "Restore guards after infrastructure teardown": both guards
  restored to `true` in the code tree, **not applied**. `git diff d447e3d` over the tree
  is empty, so the final code is identical to `d447e3d`.

State and absence proof, all read-only afterwards:

- `tools/terraform state list` returned zero lines; state `serial=23`,
  `resources=[]`.
- API `GET /version` → `9.2.41`; `GET /nodes/pve/qemu` → `[]`; VM 100 status and config
  → HTTP 500 `Configuration file 'nodes/pve/qemu-server/100.conf' does not exist`;
  `local` content for `iso`, `import` and all types → `[]`; `local-lvm` content → `[]`.
  No `vm-100`, seed or Debian image entries remained.
- Host storage configuration was unchanged: `local` (dir) and `local-lvm` (lvmthin)
  both active and enabled.
- Final `tools/terraform plan -detailed-exitcode -input=false` exited `2` with exactly
  `3 to add, 0 to change, 0 to destroy` — the expected plan for the user's fresh
  deployment.
- Preserved local inputs: `secrets/private/age-key.txt` (0600), `.git`, `terraform/`,
  `tools/`; working tree clean. The legacy repo-local controller directory present at
  that time was retired in evidence 37.
- Secret scan of the captured artifacts: 3 secret values scanned, 0 matches; pattern
  scan for age keys, `PVEAPIToken`, private-key markers, `sops:`, `age1` and
  `password` also 0 matches.

## Earlier full verification (evidence 25–34, before the teardown)

These results prove the code and the guest as it then existed; the equivalent checks were
re-run on the current guest on 2026-12-09 (evidence 40–43). Standard kernel only;
XFCE/X11 active; no locker process; T3 `0.1.12` on loopback `3773`; OpenCode `2.4.1`
with a provider request returning exact `PROVIDER_OK`; SSH key-only with no root login;
`qemu-guest-agent` active; zero failed units; Terraform plan no changes; protection
`true`; secret scans 0 hits. The rebuilt guest passed these checks after one hard reset
(32), and 3/3 later cold boots passed (34). That reset is why the first-boot stall stays
an explained-once, never-root-caused caveat; the 2026-12-09 boot did not need one.

## Verification status

| Item | Implemented | Verified |
| --- | --- | --- |
| Deployed infrastructure right now | Yes | 3 resources (VM 100, seed ISO, image); state serial 27; plan exit 0 `No changes`; `protection = true` (44) |
| Terraform image/seed/VM/guards | Yes | Applied in place (22); plan exit 0 (24); guarded replacement once (30); full teardown then redeploy 3 added (36, 38–39) |
| NoCloud seed (pycdlib, CIDATA) | Yes | Built, reopened and consumed on boot (22, 32, 40); fresh VM has `ide3` only (30, 40) |
| Ansible Debian snapshot, kernel, XFCE, LightDM, OpenCode, T3 | Yes | Converged twice, `changed=0` (23–29); guided run `ok=54 changed=33` then `ok=46 changed=0` (40–41) |
| Custom OpenCode agents and global instructions | Yes | Exact nine-file set/content/modes, hidden-entry enforcement, second run `changed=0`, real `--agent ask` returned `AGENT_CONFIG_OK` (54–58) |
| Unified deploy and readiness scripts | Yes | Guided run used plan/apply/readiness end to end (38–41); wrapper preflight path exercised without apply (37) |
| Secrets layout, controller environment, key handling | Yes | `sops filestatus`, exec-env presence check, key match, secret scans 0 hits (20, 37, 44) |
| cloud-init schema/status on a booted guest | Yes | done + valid (22, 32, 40) |
| qemu-guest-agent active | Yes | Active (22, 32, 40) |
| Ansible first run and second `changed=0` | Yes | `ok=33 changed=12` then `changed=0` (23); `ok=54 changed=33` then `ok=46 changed=0` (32, 41) |
| XFCE session, input effect, non-blank screenshot | Yes | Real screenshots 28, 29, `32-xfce-rebuilt.png` and `42-xfce-guided.png`; window-gone proof |
| T3 loopback listener and policy | Yes | `127.0.0.1:3773` active (23, 32, 42); managed policy fingerprint `968a99198e52` with `connect: true` and `remote` clients (47, 51) |
| T3 Connect through the pinned relay | Yes | `cloudflared` `2026.10.4` managed path + SHA256 match, spawned by `t3code.service`, no relay unit (49–50); `linked=true`, `reachability=reachable`, 4 QUIC connections (51–52) |
| T3 Connect enrollment on a fresh disk | Documented | Explicit `t3 connect link --headless` → approve → `systemctl restart t3code`; one enrollment per fresh disk, no identity backup (47, 50–51) |
| Real second-client UI session | Not tested | The agent has not driven T3 Code desktop or `app.t3.codes` as a second client (51–52) |
| OpenCode provider-authenticated request | Yes | Exact `PROVIDER_OK` (26, 32, 43); bounded 180 s |
| Zero failed services | Yes | 0 failed units (25, 28, 32, 34, 42) |
| Three guarded replacement applies | Yes | Unprotect 0/1/0, replace 1/0/1, reprotect 0/1/0; final plan 0, protection true, destroy plan rejected (30) |
| Three guarded teardown applies | Yes | Unprotect 0/1/0, destroy exactly 0/0/3, guards restored in code only (36); superseded by the 2026-12-09 redeploy (38–39) |
| Unattended first boot | Yes | 2026-12-09: SSH, cloud-init `done`, schema valid and guest agent active with no reset (40) |
| Fresh-boot stall root cause | Not found | Did not recur on 2026-12-09 (40); unexplained historical failure (30–31) |
| Cold boots on the earlier rebuilt guest | Yes | 3/3 passed, SSH ~12.2–12.4 s, cloud-init ~12.7–12.8 s (34) |
| Destroy/rebuild drill | Executed once | Full checks passed post-reset (30–32); repeat testing stopped by user |
| Full teardown and clean-slate state | Historical | 8e1745d/6baec71/b260dda; state was empty and API absence proven (36); now redeployed |

## History — NixOS route abandoned before deployment (evidence 12–19)

Earlier work built a NixOS image route on `nixos-agent-dev-wip`. It was abandoned before
any deployment: builds failed at store-path import and raw-read checks
(`icu4c-78.3`, `nixos-26.11.20261122.619c39f`, `hwdb.bin` and the quarantined image), with
a single targeted repair and retry also failing on a new path. No NixOS image was
published and no NixOS runtime was delivered. That route and its build-route blocker are
not part of the current Ansible design.

## Guards and state

- Proxmox deletion protection defaults to true; Terraform keeps
  `prevent_destroy = true`. After the replacement drill, the final plan was exit 0,
  live/state protection was `true`, and a `plan -destroy` was rejected (evidence 30).
  After the 2026-12-09 redeploy the final plan is exit 0 `No changes`, state and live
  protection are `true`, and `tools/terraform plan -destroy` remains rejected by
  `prevent_destroy` (evidence 44).
- `tools/deploy-agent-dev.sh` refuses any plan containing deletes or replacements and
  never passes `-replace`; the destructive three-apply replacement remains a separate,
  manually reviewed workflow.
- The legacy cloud-init `ignore_changes` exception is retained. On the current VM only
  `ide3` exists (`ide2` absent), so the exception is inert (evidence 30, 40).
- State: `terraform/terraform.tfstate` plus backup, mode 0600, Git-ignored. Local backend,
  no locking; concurrent applies are unsafe. Current state holds the three deployed
  resources at serial 27 (evidence 44). Because the only copy is local, **backing it up
  stays an open requirement**: losing it would orphan the protected VM.
- `secrets/private/` is Git-ignored and is the only copy of the age identity and active
  SSH private key. The user backs it up separately. It survived the teardown unchanged
  (age key still 0600).
- Guard commits, replacement drill: `100678d` (unprotect), `c648fd1` (allow replacement),
  `a82f626` (reprotect). Guard commits, teardown: `8e1745d` (unprotect), `6baec71`
  (allow destroy), `b260dda` (restore guards in code only). The final tree of the
  teardown equals `d447e3d`; local HEAD is `ansible-agent-dev`.

## Open follow-ups

- Keep Terraform, uv and SOPS installed as `PATH` applications (evidence 37) and keep
  `ansible/.venv` synced with `uv sync --project ansible --locked` after lock changes.
  All wrappers fail with a sync hint rather than downloading.
- Back up the local Terraform state (`terraform/terraform.tfstate`, mode 0600) together
  with `secrets/private/`. Both are single copies and Git-ignored.
- Explain or eliminate the unexplained first-boot stall (evidence 30–31). It did not
  recur on 2026-12-09 (40); if SSH times out, stop and diagnose from the console and
  evidence instead of re-applying.
- Test a real second T3 Connect client session (T3 Code desktop or `app.t3.codes`
  signed into the same account, selecting `agent-dev`); only the server side has been
  proven so far.
- Re-enroll T3 Connect on any rebuilt VM disk: `t3 connect link --headless`, approve the
  URL/code, `sudo -n systemctl restart t3code`, then wait ~30 s for startup
  reconciliation before trusting `linked`. Never log OAuth codes, tokens or the URL.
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
- `30-from-scratch-rebuild.log`, `30-agent-dev-replacement-plan.txt`,
  `30-boot-stall-console.png` — baseline plan, three guarded applies (0/1/0, 1/0/1, 0/1/0),
  final plan 0, protection true, destroy plan rejected; first boot stalled, `ide3` only.
- `31-transient-boot-debug.log`, `31-00-vga-stalled-boot-minus1.png`,
  `31-01-after-reset-login-t36s.png`, `31-02-final-login.png` — one diagnostic reset,
  boot -1 journal ends at ~04:16:38 while ICMP still answered, boot 0 healthy.
- `32-fresh-acceptance.log`, `32-xfce-rebuilt.png` — post-reset readiness; Ansible
  `ok=54 changed=33` then `ok=46 changed=0`; verify `ok=19 changed=0 failed=0`;
  GUI `ok=31 changed=3 failed=0`; exact `PROVIDER_OK`; final plan 0, protection true.
- `33-proxmox-stall-logs.log` — read-only host/API diagnostics: idle host during the
  stall, no storage fault, NVMe SMART PASSED, no AIO change justified.
- `34-cold-boots.log` — 3/3 cold boots passed, SSH ~12.2–12.4 s, cloud-init
  ~12.7–12.8 s, new boot IDs, zero failed units.
- `35-full-teardown-plan.txt`, `35-pre-teardown-terraform.tfstate`,
  `35-teardown-plan.log` — the approved 3-destroy plan and the pre-teardown state
  snapshot.
- `36-full-teardown.log` — three guarded applies (unprotect `0/1/0`, destroy exactly
  `0/0/3` for VM 100+disk, seed ISO and cached image, guards restored in code only);
  state `serial=23`, `resources=[]`; read-only API proof that VM 100, the ISO and the
  import volume are absent; final plan exit 2 with exactly 3 to add; final tree
  identical to `d447e3d`; 0 secret matches.
- `37-controller-dependencies.log` — controller dependency refactor: no bootstrap or
  repo-local tool tree, `PATH` SOPS, locked `--no-sync` uv wrappers, non-executing plan
  of `3 to add, 0 to change, 0 to destroy`.
- `38-guided-terraform-plan.log`, `38-guided-terraform-plan.json`,
  `38-guided-terraform-plan.txt` — approved saved plan: exactly `3 to add, 0 to change,
  0 to destroy`, with the three addresses and pinned artifact hashes; no secret value.
- `39-guided-terraform-apply.log` — `Apply complete! Resources: 3 added, 0 changed,
  0 destroyed.` (VM 100, seed ISO, Debian image).
- `40-guided-first-provision.log` — `tools/provision-agent-dev.sh --replace-host-key`
  exit 0: SSH reachable, cloud-init `done`, valid schema, `qemu-guest-agent: active`,
  first Ansible `ok=54 changed=33 failed=0` with the one conditional kernel reboot; no
  reset.
- `41-guided-second-ansible.log`, `41-boot-before.txt`, `41-boot-after.txt` — second
  Ansible `ok=46 changed=0 failed=0 skipped=5`; reboot task skipped; identical `boot_id`
  `f2b222d6-…` with uptime 2361 s → 2392 s; kernel `6.12.118+deb13-amd64`.
- `42-guided-verification-commands.log`, `42-guided-verify-core.log`,
  `42-guided-verify-gui.log`, `42-xfce-guided.png` — core `ok=19 changed=0 failed=0`,
  GUI `ok=31 changed=2 failed=0`; real 1280x800 screenshot with `GUI_INPUT_OK`; window
  present before input and gone after `exit`.
- `43-guided-provider.log`, `43-stdout.txt`, `43-stderr.txt` — bounded provider request
  exit 0, stdout exactly `PROVIDER_OK`, stderr only the model build line.
- `44-guided-final-plan.log`, `44-guided-state-list.log`,
  `44-guided-state-protection.log`, `44-guided-final-and-docs.log` — final plan exit 0
  `No changes`; state list shows exactly three resources; VM `protection = true`;
  command log for this documentation/commit step.
- `45-t3-connect-options.log` — `t3 connect`/policy CLI surface captured read-only before
  any change (commands, flags, JSON shapes).
- `46-t3-connect-policy-static.log` — managed Connect policy source, static checks
  (`jq`, yamllint, `ansible-lint` at production, syntax) and guest `t3 policy check` of
  the candidate against a negative control.
- `47-t3-connect-policy-apply.log` — approved policy apply through Ansible, second run
  `changed=0`, fingerprint `968a99198e52`, pre-link verify with
  `service.installed=false`/`lan.enabled=false`.
- `48-t3-connect-linked.log` — aborted link attempt that stopped at the relay download
  prompt; no URL/code, no link, no install, service unchanged.
- `49-t3-relay-static.log` — pinned relay static phase: `cloudflared` `2026.10.4`
  SHA256/version verified on the controller, lint/syntax for the changed playbooks,
  policy JSON valid, offline assertion fixtures.
- `50-t3-relay-apply.log` — relay apply: `ok=49 changed=3` (directory, binary, one
  `Restart t3code`) then `ok=48 changed=0`, `verify.yml` `ok=27 changed=0`, binary
  `0755 agent:agent` with matching SHA256, no relay unit.
- `51-t3-connect-linked.log` — link exit 0, one restart, post-link read-only checks
  (`connect.enabled=true`, `service.installed=false`, `lan.enabled=false`,
  `relayClient` managed/`2026.10.4`, single `127.0.0.1:3773` listener); OAuth material
  never written.
- `52-t3-reconcile-diagnosis.log` — read-only diagnosis: journal shows
  `T3 Connect desired link reconciled on startup` at 17:08:58, four tunnel
  registrations, reachable at 17:09:03; the earlier `not_linked` readings were
  premature, not a failure.
- `54-agent-pack-precheck.log` — genuine prechange failure: missing custom agent
  directory, `ok=17 changed=0 failed=1`.
- `55-agent-pack-apply.log` — agent-pack apply `ok=53 changed=5 failed=0`, including
  one T3 restart and the pre-existing APT-source drift cleanup.
- `56-agent-pack-idempotency.log` — second converge `ok=52 changed=0 failed=0`.
- `57-agent-pack-verify.log` — exact custom-agent directory/content/mode verification
  plus the existing runtime checks: `ok=33 changed=0 failed=0`.
- `58-custom-agent-provider.log` — real custom `ask` agent request, exit 0 with exact
  `AGENT_CONFIG_OK` and the expected agent/model banner.
- `59-agent-pack-final-59.log`, `60-agent-pack-final-60.log`,
  `61-agent-pack-final-verify.log` — final EOF-normalized source converged
  `changed=2`, then `changed=0`, with exact verification `ok=33 failed=0`.

## 2026-12-11 Agent tooling, skills, and ArtCraft implementation (unapplied)

- Replaced `frontend-design` with `design-taste-frontend` in the repository and the
  requested desktop `~/.agents/skills` copy. Upstream pin:
  `Leonxlnx/taste-skill` commit `952435f63acece7d2fcb4b4d3c1786c1c43603e0`, MIT,
  `skills/taste-skill` content copied byte-for-byte into
  `ansible/files/skills/design-taste-frontend`.
- Removed the OpenProject skill and all Go/OpenProject CLI work after scope reduction.
- Added pinned `gh 2.100.0`, `tea 0.16.0`, `uv 0.13.9`, `bun 1.3.8`, `bw 2026.11.2`, nine exact
  ArtCraft/MailCraft `.deb` packages, and the selected skill runtime packages through
  Ansible task files. Existing exact ArtCraft versions are preserved; mismatches fail.
- Migrated existing `gh` and `tea` auth files into `secrets/secrets.json` as SOPS
  ciphertext-only values; OpenProject credentials were removed from the encrypted JSON.
- Removed `NoNewPrivileges=true` from `ansible/files/t3code.service` and added a
  verification assertion for the live service property.
- Static checks passed after the final fixture comment wrap: `git diff --check`,
  `bash -n tools/*.sh`, playbook syntax, yamllint, YAML parsing, new-file production lint,
  taste-skill JSON and `.mjs` syntax, host/repo taste-skill parity, and an ArtCraft
  decision fixture. The full playbook lint
  has only the pre-existing 12 baseline findings (8 `no-relative-paths`, 3
  `risky-shell-pipe`, 1 `no-handler`) and no new findings.
- Upstream taste-skill browser tests were not completed: `frontmatter.mjs` needs an
  optional local `yaml` package and `kit-clean.mjs` performs slow per-asset browser
  renders; the run was stopped after partial output. Source JSON/Node syntax checks pass.
- Not yet applied to `agent-dev`: no Ansible converge, no live CLI/package/skill checks,
  and no second-run `changed=0` for this slice. The next gate is independent review,
  then a feature branch/PR.

## 2026-12-11 Add Bitwarden CLI and repository dependency skill

- Added pinned Bitwarden CLI `bw 2026.11.2` from the official `bw-oss-linux` native
  release artifact (`c03ed7f6612a39e9850b53db9154358e301679a162b06f31acd428be3fa6bd88`)
  to the existing tooling CLI install/verify pattern.
- Added `repo-dependency-management` skill documenting dependency types, pinning,
  placement, install/verification wiring, secret handling, and PR discipline.
- No guest apply or live `bw` authentication setup is included in this change.

## 2026-12-11 Correct MailCraft package pin

- Replaced the unrelated `ZIDAN44/mailcraft` `0.45.0` package with the actual
  installed app lineage: `UCSLabs/mailcraft` `v0.17.1`,
  `mailcraft-0.17.1-linux-x86_64.deb`, dpkg `0.17.1-1`, SHA256
  `d1255ce0ae4a9ef4e0223ff844981cedb8ef0b6dcc49a49ac55c547045fe6ad2`.
- Verified the official GitHub release digest and the downloaded Debian package
  contents (`/usr/bin/mailcraft`, `/usr/bin/mailcraft-cli`).


## 2026-12-11 Replace oversized taste-skill with proven frontend skills

- Replaced `design-taste-frontend` with `frontend-design`, `web-design-guidelines`,
  `qt-ui-design`, and `flutter-ui-design` in both `ansible/files/skills` and the
  requested desktop `~/.agents/skills` copy.
- Pinned sources: `anthropics/skills` `frontend-design` commit `c82f95bc9d46711013adb11f692bcd915f559ce0`,
  `vercel-labs/agent-skills` `web-design-guidelines` commit `18e8440f8e9eebe072fe1617bf19af957e942a97`,
  `TheQtCompanyRnD/agent-skills` `qt-ui-design` commit `6b14b705c2cda548cf7d40d0473320ffea5bb642`,
  and `thienqo/flutter-skills` `flutter-ui-design` commit `a696db8a7768d37c47a3f7d63d8dbf083ddc8b47`;
  content-tree hashes are recorded in `docs/agent-dev-tooling-design.md`.
- Updated the managed exact-set verification from six to nine skills and removed the
  taste-skill Node/Chromium runtime note.
- The earlier taste-skill upstream browser-test follow-up is closed by removal: the
  skill, its scripts, and its Node/Chromium runtime needs are no longer vendored.
- Redefined the skill content-tree hash path-independently (newline-joined
  `<file-sha256>  <relative-path>` lines ordered by bytewise relative path, no
  trailing newline) because the earlier pipeline hashed absolute staging paths and
  was not reproducible; Python and shell implementations now agree on all four values.
- Static checks on this branch: nine `SKILL.md` frontmatters parse with matching
  names; tree hashes match the pin table; repo and `~/.agents/skills` copies are
  byte-identical; each folder is byte-identical to its pinned upstream commit
  (`diff -r` against the pinned checkout); `yamllint` clean with `ansible/.yamllint`;
  all three playbooks pass `--syntax-check`; locked `ansible-lint 26.11.1`
  (`ansible/.ansible-lint`, profile moderate) reports 0 failures/0 warnings on all
  three playbooks and their includes (production profile passed); `git diff --check`
  clean. The older 12-finding lint baseline is not reproducible with the locked
  toolchain and this change introduces no findings.
- Vendored content is 11 Markdown files and 2 license texts with no scripts; all URLs
  are upstream documentation links. `web-design-guidelines` retains one upstream
  install note with a `curl` download at a `<SHA>` placeholder; the referenced file is
  already vendored and the placeholder cannot resolve.
- The frontend replacement is a repository/host skill source change only; no Ansible
  converge or guest runtime verification is claimed until the normal deployment gate.
