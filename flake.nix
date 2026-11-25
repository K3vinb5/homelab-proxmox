{
  description = "agent-dev NixOS guest: first-boot image and full secrets-enabled configuration";

  inputs = {
    # Pinned nixpkgs (nixos-unstable rev 619c39f6eac5). Resolved and recorded in flake.lock.
    nixpkgs.url = "github:NixOS/nixpkgs/619c39f6eac5d1ed6b8f073a9414baf7034b2356";

    # Pinned sops-nix revision. sops-nix follows the pinned nixpkgs through flake.lock.
    sops-nix = {
      url = "github:Mic92/sops-nix/d5abe5e53200ad48254e8e6bd95e6cef94e66577";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      sops-nix,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      nixosConfigurations = {
        # Minimal first-boot image. It carries no age identity and no sops secret, so it
        # boots and activates with no secrets present at all.
        agent-dev-image = nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            ./nix/modules/base.nix
            ./nix/modules/opencode.nix
            ./nix/hosts/agent-dev-image.nix
          ];
        };

        # Full configuration: the same base plus sops-nix secrets and the T3 service.
        # Deployed only by tools/bootstrap-agent-dev.sh after the age key is installed.
        agent-dev = nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            ./nix/modules/base.nix
            ./nix/modules/opencode.nix
            ./nix/modules/t3code.nix
            sops-nix.nixosModules.sops
            ./nix/hosts/agent-dev.nix
          ];
        };
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          age
          sops
          ssh-to-age
          nix
          nixos-rebuild
          qemu-utils
          jq
          openssh
          rsync
          shellcheck
          curl
        ];
      };

      formatter.${system} = pkgs.nixfmt-rfc-style;
    };
}
