# All provider authentication comes from the environment, never from HCL:
#   PROXMOX_VE_ENDPOINT   https://192.168.1.210:8006/
#   PROXMOX_VE_API_TOKEN  <token id>=<secret>
#   PROXMOX_VE_INSECURE   true (temporary: the Proxmox certificate is self-signed)
#
# Those variables are injected by tools/terraform (tools/with-secrets.sh) from the
# SOPS-encrypted secrets/secrets.json, never from a plaintext env file. The token belongs
# to terraform@pve!provider and is never stored in Git, state-independent config, or
# shell history.
provider "proxmox" {}
