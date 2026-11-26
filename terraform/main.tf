locals {
  # Guest identity and network facts have one source of truth: inventory/agent-dev.json.
  # Terraform only reuses these values for the VMID/name/MAC; Ansible owns day-2 in-guest
  # configuration, so nothing derived from the guest OS belongs here.
  guest = jsondecode(file("${path.root}/../inventory/agent-dev.json")).all.hosts["agent-dev"]

  # Pinned Debian 13 genericcloud image. The version, file name, URL and SHA512 are the
  # exact artifacts of the original verified deployment; the checksum is verified by the
  # provider before Proxmox imports the volume (overwrite = false, verify = true).
  debian_image_version = "20261123-2671"
  debian_image_file    = "debian-13-genericcloud-amd64-${local.debian_image_version}.qcow2"
  debian_image_url     = "https://cloud.debian.org/images/cloud/trixie/${local.debian_image_version}/${local.debian_image_file}"
  debian_image_sha512  = "76488ba3bea2349cc595fedad7748b8ba98d6b36da398eaf2bbbae3db896ba1017d4ff41cd277926784cef2c1c11145a0d600f9b4afde9b8f174d698db0cda03"

  # API-only NoCloud seed ISO built by tools/make-cloud-init-seed.py (CIDATA volume).
  # The SHA256 is both the upload checksum and part of the Proxmox file name, so a rebuilt
  # seed becomes a new file instead of a silent overwrite of a pinned artifact.
  seed_path      = "${path.root}/../build/agent-dev-seed.iso"
  seed_sha256    = filesha256(local.seed_path)
  seed_file_name = "agent-dev-seed-${substr(local.seed_sha256, 0, 16)}.iso"
}

# Downloads the pinned Debian 13 genericcloud qcow2 into the `local` storage, which already
# allows the `import` content type on this host. The provider verifies the SHA512, so a
# corrupted or substituted artifact fails the apply instead of booting an unknown image.
resource "proxmox_download_file" "debian_13_genericcloud" {
  node_name          = var.node_name
  datastore_id       = "local"
  content_type       = "import"
  url                = local.debian_image_url
  file_name          = local.debian_image_file
  checksum           = local.debian_image_sha512
  checksum_algorithm = "sha512"
  verify             = true
  overwrite          = false # a pinned image must never be silently replaced
}

# Uploads the API-only NoCloud seed ISO to the `local` ISO store over the Proxmox API.
# No snippets datastore, provider SSH connection, or `initialization {}` block is involved:
# this CD-ROM is the VM's only CIDATA source, so nothing competes with it.
resource "proxmox_virtual_environment_file" "agent_dev_seed" {
  node_name    = var.node_name
  datastore_id = "local"
  content_type = "iso"
  overwrite    = false # a pinned seed must never be silently replaced

  source_file {
    path      = local.seed_path
    file_name = local.seed_file_name
    checksum  = local.seed_sha256 # SHA256 of the source file, checked by the provider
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

  # The guest agent is enabled, but readiness is owned by tools/provision-agent-dev.sh
  # (SSH/cloud-init wait), not by the provider. With the wait disabled this is a single
  # apply, no 15-minute provider wait and no second provider phase.
  #
  # `cidrs` cannot be combined with `disabled = true` (bpg/proxmox 0.123.1), so no
  # `wait_for_ip` CIDR is set here.
  agent {
    enabled = true

    wait_for_ip {
      disabled = true
    }
  }

  # UEFI variable store. Secure Boot keys are deliberately NOT pre-enrolled so
  # unsigned out-of-tree kernel modules keep working; flip only with a reason.
  efi_disk {
    datastore_id      = "local-lvm"
    type              = "4m"
    pre_enrolled_keys = false
  }

  # Import the pinned qcow2 and size it to 200 GiB raw on local-lvm in one step.
  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 200
    file_format  = "raw"
    import_from  = proxmox_download_file.debian_13_genericcloud.id
    discard      = "on"
    iothread     = true
  }

  # No initialization {} block on purpose: the uploaded seed ISO is the only cloud-init
  # source. Provider-generated cloud-init would create a second, competing CIDATA drive.
  cdrom {
    file_id   = proxmox_virtual_environment_file.agent_dev_seed.id
    interface = "ide3"
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = local.guest.mac_address
  }

  started = true
  on_boot = true

  lifecycle {
    prevent_destroy = false

    # Temporary, source-linked workaround for a bpg/proxmox 0.123.1 legacy cloud-init readback
    # bug: the read path unconditionally reimports any pre-existing `vm-<id>-cloudinit` drive
    # (proxmoxtf/resource/vm/vm.go, findExistingCloudInitDrive:
    # https://github.com/bpg/terraform-provider-proxmox/blob/v0.123.1/proxmoxtf/resource/vm/vm.go#L5056-L5067)
    # and the update path only acts when an `initialization` block is present, with no
    # empty-block delete branch (same file, https://github.com/bpg/terraform-provider-proxmox/blob/v0.123.1/proxmoxtf/resource/vm/vm.go#L2675-L2718).
    # Absent `initialization` is the intended future state: the NoCloud ISO on ide3 is the
    # authoritative CIDATA source, and the legacy ide2 drive is temporarily retained/unused.
    # This exception is inert on a fresh rebuild, where only ide3 exists, and should be removed
    # once upstream supports deleting the drive or after the old ide2 drive disappears.
    ignore_changes = [description, initialization]

    # bpg/proxmox 0.123.1 does not treat disk.import_from as ForceNew: an image change would
    # be planned as an in-place disk swap on the running VM, so prevent_destroy would never
    # fire. Forcing whole-VM replacement whenever the download resource is replaced keeps
    # that path blocked by prevent_destroy instead of permitting a silent in-place OS swap.
    # The seed is deliberately not a trigger: cloud-init is bootstrap-only and Ansible owns
    # day-2 state, so rebuilding the ISO must not replace the VM.
    replace_triggered_by = [proxmox_download_file.debian_13_genericcloud]
  }
}
