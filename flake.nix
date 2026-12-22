{
  description = "Strata inference engine: Nix flake, packages and NixOS / Home Manager modules";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };

      strata = pkgs.callPackage ./strata.nix { };
      engines = import ./engines.nix {
        inherit pkgs;
        callPackage = pkgs.callPackage;
      };
    in
    {
      packages.${system} = {
        default = strata;
        strata = strata;
      }
      // engines.packages;

      apps.${system} = {
        default = {
          type = "app";
          program = "${strata}/bin/strata";
        };
        strata = {
          type = "app";
          program = "${strata}/bin/strata";
        };
      };

      overlays.default = final: prev: {
        strata = final.callPackage ./strata.nix { };
        strata-engines = engines.packages;
      };

      nixosModules.default = ./strata-module.nix;
      homeModules.default = ./strata-home-module.nix;

      checks.${system} = {
        strata = strata;
        strata-glimmer-hip-rx6000 = engines.packages.strata-glimmer-hip-rx6000;
      };
    };
}
