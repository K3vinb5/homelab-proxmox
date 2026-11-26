# Nonsecret outputs only: no token, no private key, no guest secret.

output "vm_id" {
  description = "Proxmox VMID of the agent VM."
  value       = proxmox_virtual_environment_vm.agent_dev.vm_id
}

output "vm_name" {
  description = "Proxmox VM name of the agent VM."
  value       = proxmox_virtual_environment_vm.agent_dev.name
}

output "vm_mac_address" {
  description = "VNIC MAC address to reserve on the Huawei router."
  value       = local.guest.mac_address
}

output "vm_ipv4_address" {
  description = "Static guest address (without prefix length)."
  value       = split("/", local.guest.ipv4_cidr)[0]
}

output "debian_image" {
  description = "Pinned Debian 13 genericcloud image metadata (non-secret artifact facts)."
  value = {
    version   = local.debian_image_version
    file_name = local.debian_image_file
    url       = local.debian_image_url
    sha512    = local.debian_image_sha512
    volume_id = proxmox_download_file.debian_13_genericcloud.id
  }
}

output "seed_iso" {
  description = "Non-secret NoCloud seed ISO volume id and SHA256."
  value = {
    volume_id = proxmox_virtual_environment_file.agent_dev_seed.id
    file_name = local.seed_file_name
    sha256    = local.seed_sha256
  }
}
