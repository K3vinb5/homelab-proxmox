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

output "disk_image" {
  description = "Local NixOS first-boot image uploaded to Proxmox (non-secret artifact metadata)."
  value = {
    file_name = proxmox_virtual_environment_file.agent_dev_image.file_name
    source    = local.image_path
    sha256    = local.image_sha256
    volume_id = proxmox_virtual_environment_file.agent_dev_image.id
  }
}
