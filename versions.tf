terraform {
  # Local state on purpose: no remote backend exists yet. State stays on this
  # desktop and must never be committed (see .gitignore).
  backend "local" {}

  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.123.1"
    }
  }
}
