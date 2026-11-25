locals {
  # Official Debian 13 (trixie) genericcloud amd64 image, pinned to an exact
  # build instead of "latest" so the checksum can never drift under Terraform.
  # Source listing: https://cloud.debian.org/images/cloud/trixie/
  # SHA512SUMS:    https://cloud.debian.org/images/cloud/trixie/20261123-2671/SHA512SUMS
  image_version   = "20261123-2671"
  image_file_name = "debian-13-genericcloud-amd64-${local.image_version}.qcow2"
  image_url       = "https://cloud.debian.org/images/cloud/trixie/${local.image_version}/${local.image_file_name}"
  image_sha512    = "76488ba3bea2349cc595fedad7748b8ba98d6b36da398eaf2bbbae3db896ba1017d4ff41cd277926784cef2c1c11145a0d600f9b4afde9b8f174d698db0cda03"

  guest_ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# Downloads the image through the Proxmox download-url API into the `local`
# storage, which already allows the `import` content type on this host.
# Proxmox verifies the sha512 itself, so a corrupted or changed upstream file
# fails the apply instead of booting.
resource "proxmox_download_file" "debian_13_genericcloud" {
  node_name          = var.node_name
  datastore_id       = "local"
  content_type       = "import"
  file_name          = local.image_file_name
  url                = local.image_url
  checksum           = local.image_sha512
  checksum_algorithm = "sha512"
  overwrite          = false # a pinned build must never be silently replaced
  verify             = true  # TLS verification against cloud.debian.org
}

resource "proxmox_virtual_environment_vm" "agent_dev" {
  node_name   = var.node_name
  vm_id       = var.vm_id
  name        = var.vm_name
  description = "Managed by Terraform (homelab-proxmox). Controller VM for the agent; do not delete casually."
  tags        = ["terraform", "agent", "dev"]

  bios          = "ovmf"
  machine       = "q35"
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]

  # Deletion protection is intentional: this VM is meant to host the agent.
  protection = true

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

    # Final state (phase 2). The pinned Debian genericcloud image shipped no
    # qemu-guest-agent, so the first apply ran with `wait_for_ip { disabled =
    # true }`; the agent was then installed from inside the guest over ordinary
    # SSH. Now the provider waits for the guest agent to report an address on
    # the LAN, so ipv4_addresses / network_interface_names are populated.
    #
    # `cidrs` cannot be combined with `disabled = true` (bpg/proxmox 0.123.1),
    # so this block never sets both. See README "Guest agent bootstrap".
    wait_for_ip {
      ipv4  = true
      cidrs = [var.lan_cidr]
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
    import_from  = proxmox_download_file.debian_13_genericcloud.id
    discard      = "on"
    iothread     = true
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = var.vm_mac_address
  }

  initialization {
    datastore_id = "local-lvm"

    dns {
      servers = var.guest_dns_servers
    }

    ip_config {
      ipv4 {
        address = var.guest_ipv4_cidr
        gateway = var.guest_gateway
      }
    }

    user_account {
      username = var.ci_user
      keys     = [local.guest_ssh_public_key]
      # No password: SSH key only, so no secret ever lands in state or logs.
    }
  }

  started = true
  on_boot = true

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [description]
  }
}
