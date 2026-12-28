{
  description = "Dan's Modular NixOS Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zaphkiel = {
      url = "github:Rexcrazy804/Zaphkiel";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    caelestia.url = "github:caelestia-dots/shell";

    dank-material-shell = {
      url = "github:AvengeMedia/DankMaterialShell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms-registry = {
      url = "github:AvengeMedia/dms-plugin-registry";
      flake = false;
    };

    yazelix = {
      url = "github:luccahuguet/yazelix/main";
      # inputs.nixpkgs.follows = "nixpkgs";
    };

    steel-plugin-nix = {
      url = "git+https://git.thesta.rs/dan/steel-plugin-nix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nu_plugin_typetree = {
      url = "github:whereiendandyoubegin/nu_plugin_typetree/0.117.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-code-nix = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nyxt-src = {
      url = "github:atlas-engineer/nyxt/d8e68c8cd1f264e1abace29c6c6e78b71d2611fe";
      flake = false;
    };

    nyxt-config = {
      url = "git+https://codeberg.org/kabouik/nyxt-config";
      flake = false;
    };

    niri-spicy = {
      url = "github:losnoco/niri/1bfaa833dce073d53d9db72c2c12a77f452864eb";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    smithay-spicy = {
      url = "github:losnoco/smithay/064e3066ea377ef8c628323031e5eb4632819c97";
      flake = false;
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
     	url = "github:nix-darwin/nix-darwin/master";
     	inputs.nixpkgs.follows = "nixpkgs";
    };

    crane.url = "github:ipetkov/crane";

    rift-src = {
      url = "github:acsandmann/rift/v0.7.2";
      flake = false;
    };

    freerdp-src = {
      url = "github:whereiendandyoubegin/freerdp";
      inputs.nixpkgs.follows = "nixpkgs";
    };
 
  };

  outputs = { self, nixpkgs, home-manager, caelestia, fenix, nyxt-src, nix-darwin, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      vm = import ./generators/vms/mac/nixos.nix {
        inherit nixpkgs;
        name = "vm";
        flake = self;
        imageOutput = "vm-image";
        specialArgs = { inherit inputs nyxt-src; };
        modules = [
          ./modules/system/overlays.nix
          ./hosts/vm/configuration.nix

          home-manager.nixosModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = ".backup";
              users.dan = import ./home/vm;
              extraSpecialArgs = { inherit inputs; };
            };
          }
        ];
        memory = 10240;
        resolution = "3024x1964"; # the MacBook's panel
        networkMode = "Emulated"; # keeps the guest online while Mullvad is connected
      };
    in {
      nixosConfigurations = {
        dan-nix = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs fenix nyxt-src; };
          modules = [
            inputs.lanzaboote.nixosModules.lanzaboote
            ./modules/system/overlays.nix
            ./hosts/desktop/configuration.nix
            ./modules/system/nix.nix
            ./modules/hardware/amd.nix
            ./modules/hardware/bluetooth.nix
            ./modules/hardware/audio.nix
            ./modules/desktop/niri.nix
            ./modules/desktop/plasma.nix
            ./modules/development/virtualisation.nix
            ./modules/development/ollama.nix
            ./modules/system/kernel.nix

            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = ".backup";
                users.dan = import ./home/desktop;
                extraSpecialArgs = { inherit inputs; };
              };
            }
          ];
        };	

        vm = vm.nixos;
      };

      darwinConfigurations."mbp" = nix-darwin.lib.darwinSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/mbp/configuration.nix
          ./modules/system/nix.nix
       	  ./modules/darwin/spotatui.nix
          home-manager.darwinModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = ".backup";
              users.dan = import ./home/mbp;
              extraSpecialArgs = { inherit inputs; };
            };
          }
         ];
       };      
	

      packages.aarch64-darwin = {
        vm = vm.launcher;
        vm-image = vm.image;
      };

      homeConfigurations."dan@dan-nix" = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = { inherit inputs; };
        modules = [
          ./home/desktop
          {
            home.username = "dan";
            home.homeDirectory = "/home/dan";
          }
        ];
      };

      hydraJobs = {
        dan-nix = self.nixosConfigurations.dan-nix.config.system.build.toplevel;
        devShell = self.devShells.${system}.default.inputDerivation;
      };

      devShells.${system}.default = pkgs.mkShell {
        buildInputs = import ./modules/development/packages.nix { inherit pkgs inputs system; lib = pkgs.lib; };
        shellHook = ''
          export EDITOR=hx
          export KUBECONFIG=$HOME/.kube/config
          echo "Development environment loaded"
        '';
      };
    };
}
