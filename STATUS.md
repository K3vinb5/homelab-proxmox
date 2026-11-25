# STATUS

Last executed: 2026-11-25 (phase 1 + phase 2 applied). Machine: desktop →
Proxmox VE 9.2.41 `pve` at `https://192.168.1.210:8006/`.

## Applied changes

| Phase | Command | Result |
| --- | --- | --- |
| 1 | `terraform apply /tmp/opencode/agent-dev-phase1.tfplan` | `2 added, 0 changed, 0 destroyed` (image + VM) |
| 2 | `terraform apply /tmp/opencode/agent-dev-phase2.tfplan` | `0 added, 1 changed, 0 destroyed` (`agent.wait_for_ip` only) |
| check | `terraform plan -detailed-exitcode` after phase 2 | exit 0, no changes |

No destroy, no replacement, no hardware change, no host change.

## Live VM (verified via API and inside the guest)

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
- Terraform state now holds `ipv4_addresses = [["127.0.0.1"], ["192.168.1.211"]]`,
  `network_interface_names = ["lo", "eth0"]`, `mac_addresses` includes
  `02:AD:DE:00:00:64`. `wait_for_ip { ipv4 = true, cidrs = ["192.168.1.0/24"] }`.

## Guards

- Proxmox deletion protection `protection=1`; Terraform `prevent_destroy = true`.
- `terraform plan -destroy` is a non-executing guard test and must fail with
  `prevent_destroy` (see evidence 06).
- State: `terraform.tfstate` + `.backup`, mode 0600, both Git-ignored. No state
  or secrets are in Git.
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

Note: the first SSH readiness loop failed on a zsh quoting mistake in the retry
helper (the whole option string was passed as one `-i` argument). No
configuration changed; the loop was rerun with explicit `ssh -i ... -o ...`
arguments and connected on the first attempt of the retry
(`02-guest-wait-ssh.log`).

## Unresolved / follow-ups

- Static IP `192.168.1.211` still depends on a Huawei DHCP reservation for MAC
  `02:ad:de:00:00:64`; the VM otherwise works only while the address is free.
- `PROXMOX_VE_INSECURE=true` remains a temporary bootstrap exception until the
  Proxmox certificate is trusted.
- Local state without locking; remote state + locking is still pending.
- Secure Boot keys are not pre-enrolled (`pre_enrolled_keys = false`).
- No guest bootstrap beyond `cloud-init` + `qemu-guest-agent`; no Ansible yet.
