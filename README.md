# homelab-proxmox

Terraform for the Proxmox VE 9.2 `pve` node. Both phases were applied on
2026-11-25: the VM is live, SSH works with the dedicated key, `qemu-guest-agent`
is active and the provider's IP wait is in its final form. Executed checks live in
`STATUS.md`; the pre-apply explanation is kept below as the record of why the
bootstrap is split in two.

`SPEC.md` is the binding specification. Read it before changing anything here.

## What this creates (when applied, separately approved)

| Resource | Purpose |
| --- | --- |
| `proxmox_download_file.debian_13_genericcloud` | Pinned Debian 13 genericcloud amd64 qcow2 in `local:import` |
| `proxmox_virtual_environment_vm.agent_dev` | VMID 100 `agent-dev`: 8 vCPU, 12 GiB RAM, 200 GiB thin disk on `local-lvm`, `vmbr0`, q35/OVMF, guest agent, cloud-init user `agent` |

Deletion is blocked from both sides: Proxmox `protection = true` and Terraform
`lifecycle { prevent_destroy = true }`. Removing the VM requires editing both
on purpose.

## Pinned versions

- Terraform CLI: `1.17.2` (`~/.local/bin/terraform`), archive
  `terraform_1.17.2_linux_amd64.zip` sha256
  `e6f16b2f0b137ee5729caa8c4e79a3bae4ee261acd198a1fcfa8584a6296605b`
  (verified against `releases.hashicorp.com/terraform/1.17.2/terraform_1.17.2_SHA256SUMS`).
- Provider: `bpg/proxmox` `0.123.1` (exact), lock file committed.
- Image: `debian-13-genericcloud-amd64-20261123-2671.qcow2`
  - URL: https://cloud.debian.org/images/cloud/trixie/20261123-2671/debian-13-genericcloud-amd64-20261123-2671.qcow2
  - sha512: `76488ba3bea2349cc595fedad7748b8ba98d6b36da398eaf2bbbae3db896ba1017d4ff41cd277926784cef2c1c11145a0d600f9b4afde9b8f174d698db0cda03`
  - from https://cloud.debian.org/images/cloud/trixie/20261123-2671/SHA512SUMS
  - Verified locally before writing this file; Proxmox re-verifies the same
    sha512 during download (`checksum_algorithm = "sha512"`).
- SSH keypair: `~/.ssh/homelab_agent_dev_ed25519` (ed25519, no passphrase),
  fingerprint `SHA256:hB1NG8KYzHDYYJn8KswI9Jcpco5qR5+TRkknYc1TQKI`.
  Only the `.pub` is read by Terraform; the private key stays on this desktop.

## Prerequisites

1. Credentials file `~/.config/proxmox/terraform.env` (mode 0600) exporting
   `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`.
   Terraform never reads this file itself; the shell exports it.
2. `192.168.1.211` free on the LAN and **reserved on the Huawei router** for
   MAC `02:ad:de:00:00:64`.
3. `~/.local/bin` on `PATH`.

## Safe commands

Never echo the token: export it into the shell once.

```sh
cd ~/Projects/homelab-proxmox
set -a; . ~/.config/proxmox/terraform.env; set +a
```

### Phase 1 — plan/apply (executed 2026-11-25)

```sh
terraform init            # already done; writes .terraform/ and .terraform.lock.hcl
terraform fmt -check -diff
terraform validate
terraform plan -detailed-exitcode -out=/tmp/opencode/agent-dev-phase1.tfplan
# 0 = no changes, 2 = changes pending, 1 = error
terraform show -no-color /tmp/opencode/agent-dev-phase1.tfplan > /tmp/opencode/homelab-proxmox-plan-phase1.txt
```

Applied 2026-11-25 after independent review — `2 added, 0 changed, 0 destroyed`:

```sh
terraform apply /tmp/opencode/agent-dev-phase1.tfplan
```

Phase 1 deliberately sets `wait_for_ip { disabled = true }` because the pinned
image has no `qemu-guest-agent` (official manifest: 322 packages, `cloud-init`
present, `qemu-guest-agent` absent). The apply therefore returns with
`ipv4_addresses`, `ipv6_addresses`, `network_interface_names` and `mac_addresses`
empty — that is expected, not a failure.

### Phase 1 guest fixup — ordinary SSH from this desktop (executed)

Wait for the guest to finish cloud-init (tens of seconds to a couple of
minutes), then:

```sh
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 'cloud-init status --long'
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 \
  'sudo apt-get update && sudo apt-get install -y qemu-guest-agent && sudo systemctl enable --now qemu-guest-agent'
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 \
  'systemctl is-active qemu-guest-agent && sudo -n true && echo sudo-ok'
```

No host root SSH, no snippets, no Terraform SSH provisioners, no private key in
Terraform or state.

Verify the static network (all read-only):

```sh
# only if host access already exists — do not add host SSH just for this
# qm cloudinit dump 100 network

# from the guest
ssh -i ~/.ssh/homelab_agent_dev_ed25519 agent@192.168.1.211 \
  'cat /etc/netplan/50-cloud-init.yaml; ip -4 addr show; ip route show default; resolvectl status --no-pager | sed -n "1,20p"'
```

Proxmox writes a nocloud v1 network config containing the NIC MAC address
(`02:ad:de:00:00:64`), and cloud-init's netplan renderer matches that MAC when
it writes `/etc/netplan/50-cloud-init.yaml`. That is why no `cicustom` network
snippet is required.

### Phase 2 — restore agent IP waiting (executed 2026-11-25)

Edit the `agent` block in `main.tf` back to:

```hcl
wait_for_ip {
  ipv4  = true
  cidrs = [var.lan_cidr]
}
```

Then:

```sh
terraform fmt -check -diff
terraform validate
terraform plan -detailed-exitcode -out=/tmp/opencode/agent-dev-phase2.tfplan
terraform show -no-color /tmp/opencode/agent-dev-phase2.tfplan > /tmp/opencode/homelab-proxmox-plan-phase2.txt
terraform apply /tmp/opencode/agent-dev-phase2.tfplan
```

Result on 2026-11-25: `0 added, 1 changed, 0 destroyed` (only
`agent.wait_for_ip`), no replacement or hardware change. A following
`terraform plan -detailed-exitcode` exited 0 with no changes, and state now holds
`ipv4_addresses = [["127.0.0.1"], ["192.168.1.211"]]` plus
`network_interface_names = ["lo", "eth0"]`.

Keep `protection = true` and `lifecycle { prevent_destroy = true }` in both
phases. Do not lift deletion protection before the guest agent is active and the
VM is reachable — this VM hosts the agent itself. `terraform plan -destroy` is a
safe guard test: it must fail with `prevent_destroy`.

## Current limitations

- **Local state, no locking.** State is `terraform.tfstate` in this directory,
  mode 0600, and Git-ignored. Do not run two applies at once; external
  locking/remote state is a follow-up.
- **Self-signed certificate.** `PROXMOX_VE_INSECURE=true` is a temporary
  bootstrap exception and must be removed once certificate trust is configured.
  The same flag is why `verify = true` on the image download matters.
- **Static IP not yet reserved.** `192.168.1.211` must be confirmed unused and
  reserved on the Huawei router before apply, otherwise the VM risks a conflict.
- **No root SSH.** The provider uses only the API token; no SSH-backed provider
  operations are configured.
- **Single node.** Everything is pinned to `node_name = "pve"`; there is no
  cluster, HA, or migration support here.
- **Cloud-init only, no QEMU guest agent in the image.** The pinned Debian
  genericcloud build ships `cloud-init` but not `qemu-guest-agent`, so phase 1
  disables the provider's IP wait and leaves the address attributes empty until
  the agent is installed from inside the guest (see above).
- **Secure Boot keys not pre-enrolled** on the EFI disk (`pre_enrolled_keys =
  false`) so unsigned out-of-tree modules remain loadable.
- **`proxmox_vm` is deliberately not used**: the provider docs for 0.123.1 mark
  it `DO NOT USE` (experimental Plugin Framework PoC). The stable
  `proxmox_virtual_environment_vm` resource and the current `proxmox_download_file`
  resource are used instead.
