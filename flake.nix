{
  description = "NixOS server on a Raspberry Pi 4B: Hermes Agent, Tailscale, encrypted backups";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    hermes-agent.url = "github:NousResearch/hermes-agent";
  };

  outputs =
    { self, nixpkgs, hermes-agent }:
    let
      system = "aarch64-linux";
    in
    {
      nixosConfigurations.pi = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
          hermes-agent.nixosModules.default
          ./hosts/pi
        ];
      };

      packages.${system}.image = self.nixosConfigurations.pi.config.system.build.sdImage;
    };
}
