# Shared base for both agent-dev NixOS configurations.
#
# Non-secret guest facts come from inventory/agent-dev.json, which Terraform also reads.
# The network configuration matches the NIC by MAC address, never by interface name.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  inventory = builtins.fromJSON (builtins.readFile ../../inventory/agent-dev.json);

  sshPublicKey = lib.removeSuffix "\n" (builtins.readFile ../../inventory/agent-dev.pub);
in
{
  # Release of the pinned nixpkgs in flake.lock.
  system.stateVersion = "26.11";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelModules = [
    "virtio_console"
    "virtio_net"
  ];
  # Labels match the ESP and root filesystem the qemu-efi image is built with; the image
  # module's own definitions take precedence there, these defaults cover a plain rebuild.
  fileSystems."/" = lib.mkDefault {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };
  fileSystems."/boot" = lib.mkDefault {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
  };

  boot.initrd.availableKernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_scsi"
    "sd_mod"
    "sr_mod"
  ];

  networking.hostName = inventory.name;
  networking.useNetworkd = true;
  networking.useDHCP = false;

  systemd.network.networks."10-lan" = {
    matchConfig.MACAddress = inventory.mac_address;
    address = [ inventory.ipv4_cidr ];
    routes = [ { Gateway = inventory.gateway; } ];
    networkConfig.DNS = inventory.dns_servers;
  };

  # networkd hands each link's DNS servers to resolved, which owns /etc/resolv.conf.
  services.resolved.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  services.qemuGuest.enable = true;

  users.mutableUsers = false;
  users.users.agent = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = [ "wheel" ];
    home = "/home/agent";
    createHome = true;
    shell = pkgs.bash;
    openssh.authorizedKeys.keys = [ sshPublicKey ];
  };

  # Passwordless sudo for the scripted remote rebuild. SSH stays key-only.
  security.sudo.wheelNeedsPassword = false;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "agent"
    ];
  };

  # Minimal image: no local documentation closure.
  documentation.enable = false;

  environment.systemPackages = with pkgs; [
    curl
    git
    jq
    rsync
    opencode
    t3code
  ];
}
