{
  description = "VoShooter - a top-down arena shooter";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    systems.url = "github:nix-systems/x86_64-linux";
  };

  outputs =
    {
      self,
      nixpkgs,
      systems,
    }:
    let
      eachSystem =
        f:
        nixpkgs.lib.genAttrs (import systems) (
          system: f nixpkgs.legacyPackages.${system}
        );
    in
    {
      packages = eachSystem (pkgs: rec {
        server = pkgs.callPackage ./nix/package.nix { variant = "server"; };
        client = pkgs.callPackage ./nix/package.nix { variant = "client"; };
        client-jar = pkgs.callPackage ./nix/package.nix { variant = "client-jar"; };
        default = server;
      });

      nixosModules.default = import ./nix/nixos-module.nix { inherit self; };
    };
}
