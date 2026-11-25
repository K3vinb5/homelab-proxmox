# First-boot image configuration.
#
# Deliberately secret-free: no sops-nix module, no age identity, no secret-dependent
# service. The guest must boot and finish activation with nothing but this image, then
# tools/bootstrap-agent-dev.sh installs the age key and switches to `agent-dev`.
{
  # The qemu-efi variant (nixos/modules/virtualisation/disk-image.nix) already provides
  # UEFI boot, qcow2 output, boot.growPartition and an auto-resizing root filesystem.
  # This extra module only pins a modest disk size for the image; Terraform grows the
  # virtual disk later and the guest expands the partition and filesystem on boot.
  image.modules.qemu-efi = {
    virtualisation.diskSize = 8192;
  };
}
