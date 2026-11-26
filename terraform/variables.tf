variable "node_name" {
  description = "Proxmox node that hosts the agent VM."
  type        = string
  default     = "pve"
}

variable "vm_protection_enabled" {
  description = "Proxmox deletion protection for the agent VM. Default true; only an explicitly reviewed replacement plan sets it false for that run."
  type        = bool
  default     = false
}
