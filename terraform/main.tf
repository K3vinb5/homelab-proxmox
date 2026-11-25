locals {
  # Guest identity and network facts have one source of truth: inventory/agent-dev.json.
  # NixOS owns the in-guest network configuration; Terraform only reuses these values for
  # the VMID/name/MAC and for the guest-agent address the provider waits for.
  guest = jsondecode(file("${path.root}/../inventory/agent-dev.json"))

  # Local NixOS first-boot image built by tools/build-agent-dev.sh. The SHA256 is both the
  # upload checksum and part of the Proxmox file name, so a rebuilt image becomes a new
  # file instead of a silent overwrite of a pinned artifact (overwrite = false).
  image_path      = "${path.root}/../build/agent-dev.qcow2"
  image_sha256    = filesha256(local.image_path)
  image_file_name = "agent-dev-${substr(local.image_sha256, 0, 16)}.qcow2"
}

# Uploads the locally built, checksum-pinned qcow2 into the `local` storage, which already
# allows the `import` content type on this host. The provider verifies the SHA256 before
# upload, so a corrupted or substituted artifact fails the apply instead of booting.
resource "proxmox_virtual_environment_file" "agent_dev_image" {
  node_name    = var.node_name
  datastore_id = "local"
  content_type = "import"
  overwrite    = false # a pinned build must never be silently replaced

  source_file {
    path      = local.image_path
    file_name = local.image_file_name
    checksum  = local.image_sha256 # SHA256 of the source file, checked by the provider
  }
}

resource "proxmox_virtual_environment_vm" "agent_dev" {
  node_name   = var.node_name
  vm_id       = local.guest.vm_id
  name        = local.guest.name
  description = "Managed by Terraform (homelab-proxmox). Controller VM for the agent; do not delete casually."
  tags        = ["terraform", "agent", "dev"]

  bios          = "ovmf"
  machine       = "q35"
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]

  # Deletion protection is intentional: this VM is meant to host the agent. The default is
  # true; only an explicitly reviewed replacement plan sets it false for that one run.
  protection = var.vm_protection_enabled

  cpu {
    type    = "x86-64-v2-AES"
    cores   = 8
    sockets = 1
  }

  memory {
    dedicated = 12288
  }

  agent {
    enabled = true
    timeout = "15m"

    # The NixOS image declares qemu-guest-agent from first boot, so the provider can wait
    # for the guest agent to report an address on the LAN in a single phase. The transitional
    # Debian phase-1/phase-2 workaround (wait disabled, agent installed over SSH) is gone.
    #
    # `cidrs` cannot be combined with `disabled = true` (bpg/proxmox 0.123.1), so this block
    # never sets both. See README "Guest agent bootstrap".
    wait_for_ip {
      ipv4  = true
      cidrs = [local.guest.lan_cidr]
    }
  }

  # UEFI variable store. Secure Boot keys are deliberately NOT pre-enrolled so
  # unsigned out-of-tree kernel modules keep working; flip only with a reason.
  efi_disk {
    datastore_id      = "local-lvm"
    type              = "4m"
    pre_enrolled_keys = false
  }

  # Import the pinned qcow2 and grow it to the requested size in one step.
  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 200
    file_format  = "raw"
    import_from  = proxmox_virtual_environment_file.agent_dev_image.id
    discard      = "on"
    iothread     = true
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = local.guest.mac_address
  }

  # No initialization {} block on purpose: the NixOS image owns users, SSH keys, static
  # network configuration and the guest agent. No cloud-init drive, user or network exists.

  started = true
  on_boot = true

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [description]

    # bpg/proxmox 0.123.1 does not treat disk.import_from as ForceNew: an image change is
    # planned as an in-place disk swap on the running VM, so prevent_destroy would never fire.
    # Forcing a whole-VM replacement whenever the image resource is replaced keeps that path
    # blocked by prevent_destroy instead of permitting a silent in-place OS swap.
    # Known limit (Terraform semantics, verified in a scratch test): a first-time creation of
    # the image resource is not a "replacement", so the initial image cutover still needs an
    # explicit reviewed `-replace`; this guard covers later image rebuilds once state holds it.
    replace_triggered_by = [proxmox_virtual_environment_file.agent_dev_image]
  }
}
