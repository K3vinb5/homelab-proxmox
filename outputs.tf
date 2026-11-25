# Nonsecret outputs only: no token, no private key, no cloud-init password.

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
  value       = var.vm_mac_address
}

output "vm_ipv4_address" {
  description = "Static guest address (without prefix length)."
  value       = split("/", var.guest_ipv4_cidr)[0]
}

output "cloud_image" {
  description = "Pinned Debian cloud image that the system disk is imported from."
  value = {
    file_name          = local.image_file_name
    url                = local.image_url
    sha512             = local.image_sha512
    checksum_algorithm = "sha512"
    volume_id          = proxmox_download_file.debian_13_genericcloud.id
  }
}
