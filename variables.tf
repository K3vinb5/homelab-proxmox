variable "node_name" {
  description = "Proxmox node that hosts the agent VM."
  type        = string
  default     = "pve"
}

variable "vm_id" {
  description = "VMID of the agent VM. 100 is reserved for it in SPEC.md."
  type        = number
  default     = 100
}

variable "vm_name" {
  description = "Guest hostname / Proxmox VM name."
  type        = string
  default     = "agent-dev"
}

variable "guest_ipv4_cidr" {
  description = "Static guest IPv4 address in CIDR notation (must be reserved on the Huawei router before apply)."
  type        = string
  default     = "192.168.1.211/24"

  validation {
    condition     = can(cidrhost(var.guest_ipv4_cidr, 0))
    error_message = "guest_ipv4_cidr must be a valid IPv4 CIDR such as 192.168.1.211/24."
  }
}

variable "guest_gateway" {
  description = "LAN gateway for the agent VM."
  type        = string
  default     = "192.168.1.1"
}

variable "guest_dns_servers" {
  description = "DNS servers handed to the guest via cloud-init."
  type        = list(string)
  default     = ["1.1.1.1"]
}

variable "lan_cidr" {
  description = "LAN prefix the provider waits for the guest agent to report."
  type        = string
  default     = "192.168.1.0/24"
}

variable "vm_mac_address" {
  description = "Stable, locally administered unicast MAC for the VNIC. Reserve it on the Huawei router."
  type        = string
  default     = "02:ad:de:00:00:64"

  validation {
    condition     = can(regex("^[0-9a-f]{2}(:[0-9a-f]{2}){5}$", var.vm_mac_address))
    error_message = "vm_mac_address must be lower-case colon-separated hex, e.g. 02:ad:de:00:00:64."
  }
}

variable "ssh_public_key_path" {
  description = "Dedicated public key injected into cloud-init. The private key never leaves this desktop."
  type        = string
  default     = "~/.ssh/homelab_agent_dev_ed25519.pub"
}

variable "ci_user" {
  description = "Non-root cloud-init user with sudo."
  type        = string
  default     = "agent"
}
