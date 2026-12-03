{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    # Temporary: only used by hosts/keeper/immich-2511.nix
    nixpkgs-2511.url = "github:nixos/nixpkgs/nixos-25.11";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    darwin.url = "github:lnl7/nix-darwin/nix-darwin-26.05";
    darwin.inputs.nixpkgs.follows = "nixpkgs";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    private.url = "git+ssh://git@github.com/skogsbrus/os-private";
    foldl.url = "git+ssh://git@github.com/skogsbrus/foldl";
    foldl.inputs.nixpkgs.follows = "unstable";
    foldl.inputs.home-manager.follows = "home-manager";
  };

  outputs = { self, nixpkgs, nixpkgs-2511, unstable, home-manager, darwin, agenix, private, foldl }:
  let
      skogsbrus = import ./lib { inherit nixpkgs; };
  in
    {
      nixosConfigurations = {
        keeper = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit
              agenix
              skogsbrus
              nixpkgs-2511
              private
              unstable;
          };
          modules = [
            ./hosts/keeper
            agenix.nixosModules.age
            private.keeper
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/keeper/home.nix ];
              };
            }
          ];
        };
        router = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit agenix private;
          };
          modules = [
            ./hosts/router
            agenix.nixosModules.age
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/router/home.nix ];
              };
            }
          ];
        };
        void0 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            ./hosts/void0
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/void0/home.nix ];
              };
            }
          ];
        };
        vm-airm2 = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = {
            inherit
              agenix
              skogsbrus
              unstable;
          };
          modules = [
            ./hosts/vm-airm2
            agenix.nixosModules.age
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/vm-airm2/home.nix ];
              };
            }
          ];
        };
        vm-prom2 = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = {
            inherit
              agenix
              skogsbrus
              unstable;
          };
          modules = [
            ./hosts/vm-prom2
            agenix.nixosModules.age
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/vm-prom2/home.nix ];
              };
            }
          ];
        };
        workstation = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit
              agenix
              skogsbrus
              unstable;
          };
          modules = [
            ./hosts/workstation
            agenix.nixosModules.age
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/workstation/home.nix ];
              };
            }
          ];
        };
      };

      checks.x86_64-linux.tank-unlock =
        nixpkgs.legacyPackages.x86_64-linux.testers.runNixOSTest ./tests/tank-unlock.nix;
      checks.x86_64-linux.trial-boot =
        nixpkgs.legacyPackages.x86_64-linux.testers.runNixOSTest ./tests/trial-boot.nix;

      darwinConfigurations = {
        airm2 = darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          modules = [
            ./hosts/airm2
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/airm2/home.nix ];
              };
            }
          ];
        };
        JOHANAN-M-V3H2 = darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          modules = [
            ./hosts/JOHANAN-M-V3H2
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/JOHANAN-M-V3H2/home.nix ];
              };
            }
          ];
        };
        JOHANAN-M-1H6F = darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          modules = [
            ./hosts/prom2
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.sharedModules = [ foldl.homeManagerModules.default ];
              home-manager.users.johanan = { ... }: {
                _module.args.unstable = unstable;
                imports = [ ./hosts/prom2/home.nix ];
              };
            }
          ];
        };
      };
    };
}

