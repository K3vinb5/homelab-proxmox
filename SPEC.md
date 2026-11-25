# Proxmox Infrastructure Specification

Status: phase 1 and phase 2 applied 2026-11-25; VM live and verified. Executed evidence and unresolved items are in `STATUS.md`.

## Verified baseline

- One standalone Proxmox VE 9.2.41 node named `pve`, API `https://192.168.1.210:8006/`.
- Intel i5-12450H, 12 logical CPUs, 31.09 GiB RAM, approximately 29.24 GiB free at inventory.
- `local` directory storage: 83.08 GiB available; `local-lvm` LVM-thin: 1754.72 GiB available.
- No existing VMs or containers. `vmbr0` is active on `nic0`, address `192.168.1.210/24`, gateway `192.168.1.1`.
- API authentication uses the dedicated `terraform@pve!provider` token. The token is read from `~/.config/proxmox/terraform.env` (0600), never from Git or HCL literals.
- The installed certificate is self-signed; `PROXMOX_VE_INSECURE=true` is a temporary bootstrap exception to be removed after certificate trust is configured.

## Initial scope

1. Install a verified Terraform CLI for the user, without requiring sudo.
2. Create a local Git-managed Terraform project using `bpg/proxmox` version `0.123.1` with a committed dependency lock file.
3. Keep Terraform state on this desktop, outside the Proxmox host and agent VM. State and secrets must be ignored by Git and mode-restricted. Add external locking state later before multiple agents apply concurrently.
4. Download a pinned official Debian 13 generic-cloud amd64 image through supported Proxmox APIs and verify its published checksum before use.
5. Create one VM named `agent-dev` (VMID 100) using `local-lvm`, `vmbr0`, UEFI/q35 as supported by the provider, QEMU guest agent, and cloud-init.
6. Initial size: 8 vCPUs, 12 GiB RAM (user-approved reduction from 16 GiB), 200 GiB thin-provisioned system disk. Do not enable CPU nesting or PCI passthrough without a separate verified need.
7. Create a non-root cloud-init user named `agent` with sudo and a dedicated SSH public key. Do not put passwords or private keys in Terraform, cloud-init, Git, state outputs, or logs.
8. Start the VM at boot, but protect it with both Proxmox deletion protection and Terraform `prevent_destroy` so an agent cannot casually delete its own controller.
9. Proposed guest address: `192.168.1.211/24`, gateway `192.168.1.1`, DNS `1.1.1.1`. This address requires confirmation as unused and a Huawei reservation for the VM NIC before apply.
10. Do not configure host networking, PCI passthrough, host reboots, storage deletion, migration of existing Docker services, or backups in this first change.

## Guest agent bootstrap (two phases)

The pinned image `debian-13-genericcloud-amd64-20261123-2671` does not ship `qemu-guest-agent`: its official build manifest lists 322 packages including `cloud-init` but no `qemu-guest-agent`. Proxmox can therefore not report a guest IP on first boot, and the `bpg/proxmox` provider's `agent.wait_for_ip` default would block the first apply until timeout.

- **Phase 1 (first apply).** `agent { enabled = true }` with `wait_for_ip { disabled = true }`. The provider skips the IP lookup, so `ipv4_addresses`, `ipv6_addresses`, `network_interface_names` and `mac_addresses` are empty in state. `cidrs`/`interfaces` must not be set alongside `disabled = true`; the provider rejects that combination.
- **Phase 1 guest fixup (ordinary SSH, no host root SSH).** From the desktop, as `agent@192.168.1.211` with the dedicated key: `sudo apt-get update && sudo apt-get install -y qemu-guest-agent && sudo systemctl enable --now qemu-guest-agent`. No snippets, no Terraform provisioners, no private keys in Terraform.
- **Phase 2 (second plan/apply).** Restore `wait_for_ip { ipv4 = true; cidrs = [var.lan_cidr] }` and re-plan/re-apply so the provider verifies the agent-reported address. Resource sizing does not change between phases.

Deletion protection (`protection = true` plus `lifecycle { prevent_destroy = true }`) must stay in place for both phases; it must not be lifted before the guest agent is active and the VM is reachable, because the VM is the agent's own controller.

Static networking does not need `cicustom` snippets: Proxmox writes a nocloud v1 network config that includes the NIC MAC address, and cloud-init's netplan renderer matches that MAC when writing `/etc/netplan/50-cloud-init.yaml`. The address is verified from the host with the read-only `qm cloudinit dump 100 network` only when host access already exists, and otherwise from the guest with `/etc/netplan/50-cloud-init.yaml`, `ip -4 addr`, `ip route` and `resolvectl status`.

### Current state (verified 2026-11-25)

- Phase 1 applied: 2 resources added (image + VM), 0 changed, 0 destroyed.
- Guest: Debian 13.8 trixie, `agent-dev`, 8 vCPU, MemTotal 12185228 kB, 200 GiB root, `192.168.1.211/24` on `eth0` with MAC `02:ad:de:00:00:64`, gateway `192.168.1.1`, DNS `1.1.1.1`, `agent` has sudo, outbound HTTPS 200.
- `qemu-guest-agent` installed over ordinary SSH from the desktop; unit is **static** (Debian ships it that way) and `systemctl is-active` reports `active`.
- Phase 2 applied: 0 added, 1 changed, 0 destroyed — only `agent.wait_for_ip` moved to `ipv4 = true; cidrs = [var.lan_cidr]`. A follow-up plan reports no changes and state now holds `ipv4_addresses = [["127.0.0.1"], ["192.168.1.211"]]` and `network_interface_names = ["lo", "eth0"]`.
- Deletion protection stays `protection = 1` in Proxmox and `prevent_destroy` in Terraform; `terraform plan -destroy` is rejected by the lifecycle policy.

## Acceptance gates

### Before apply

- `terraform fmt -check`, `terraform validate`, and `terraform plan` succeed.
- The plan creates only the approved image/VM resources and never prints the API token or SSH private key.
- The Debian image URL and checksum are recorded.
- The user reviews the plan and confirms `192.168.1.211` or selects a replacement address.

### After apply (separate approval)

Phase 1 (agent disabled wait):

- The VM exists with the approved CPU/RAM/disk, deletion protection enabled, and the plan shows no drift after `wait_for_ip { disabled = true }`.
- The VM answers on `192.168.1.211` and SSH accepts the dedicated key for `agent`; `qemu-guest-agent` is then installed and started from inside the guest.

Phase 2 (agent wait restored):

- API reports guest-agent connectivity and the expected address; `wait_for_ip` no longer times out.
- `agent` can use sudo, DNS and outbound HTTPS.
- Proxmox deletion protection is enabled and a destroy plan is rejected by Terraform lifecycle policy.

## Operational boundary

The agent may inspect and plan autonomously. Initial applies require user review. Host power, host networking, authentication/permissions, deletion protection, state migration, and destruction of the controller VM remain explicit-review operations even though the current broad API role technically permits some of them.
