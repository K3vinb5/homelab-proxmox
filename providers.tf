# All provider authentication comes from the environment, never from HCL:
#   PROXMOX_VE_ENDPOINT   https://192.168.1.210:8006/
#   PROXMOX_VE_API_TOKEN  <token id>=<secret>   (read from ~/.config/proxmox/terraform.env)
#   PROXMOX_VE_INSECURE   true (temporary: the Proxmox certificate is self-signed)
#
# The token belongs to terraform@pve!provider and is never stored in Git,
# state-independent config, or shell history.
provider "proxmox" {}
