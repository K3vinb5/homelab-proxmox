# Full agent-dev configuration: base + sops-nix secrets + T3 Code service.
#
# Deployed by tools/bootstrap-agent-dev.sh with a scripted `nixos-rebuild switch` only
# after /var/lib/sops-nix/key.txt holds the agent-dev age identity on the guest.
{
  # Inherits everything from nix/modules/base.nix, nix/modules/opencode.nix and
  # nix/modules/t3code.nix. Deliberately no extra host state: the guest is disposable and
  # every persistent setting must come from Git.
}
