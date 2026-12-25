{
  nixpkgs,
  name,
  modules ? [ ],
  specialArgs ? { },
  hostSystem ? "aarch64-darwin",
  guestSystem ? "aarch64-linux",
  flake ? null, 
  resolution ? null, 
  homeSize ? "256G", 
  ...
}@args:
let
  inherit (nixpkgs) lib;
  hostPkgs = nixpkgs.legacyPackages.${hostSystem};

  guest =
    { modulesPath, ... }:
    {
      imports = [
        (modulesPath + "/profiles/qemu-guest.nix")
      ];

      nixpkgs.hostPlatform = lib.mkDefault guestSystem;
      networking.hostName = lib.mkDefault name;

      boot.loader.systemd-boot.enable = lib.mkDefault true;
      boot.growPartition = true;
      fileSystems = {
        "/" = {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
          autoResize = true;
          options = [ "discard" ];
        };
        "/boot" = {
          device = "/dev/disk/by-label/ESP";
          fsType = "vfat";
          options = [ "umask=0077" ];
        };
        "/home" = {
          device = "/dev/disk/by-label/home";
          fsType = "ext4";
          options = [ "discard" ];
          neededForBoot = true;
        };
      };

      hardware.graphics.enable = true;
      boot.kernelParams = lib.optional (resolution != null) "video=Virtual-1:${resolution}";

      services.qemuGuest.enable = true; 
      services.spice-vdagentd.enable = true; 

      nix.settings.experimental-features = [ "nix-command" "flakes" ];
      # With this in place a bare `nixos-rebuild switch` in the guest builds
      # nixosConfigurations.<hostName> from the tree the image was made from.
      environment.etc = lib.mkIf (flake != null) { nixos.source = "${flake}"; };
    };

  nixos = lib.nixosSystem {
    inherit specialArgs;
    modules = [ guest ] ++ modules;
  };

  image = import ../nixos-image.nix {
    pkgs = hostPkgs;
    inherit nixos name;
  };
in
{
  inherit nixos image;

  launcher = import ./utm.nix (
    {
      pkgs = hostPkgs;
      inherit name image;
      icon = "nixos";
      dynamicResolution = resolution == null;
      dataDisks.home = {
        size = homeSize;
        mkfs = [
          "${hostPkgs.e2fsprogs.bin}/bin/mke2fs"
          "-q"
          "-t"
          "ext4"
          "-L"
          "home"
          "-E"
          "lazy_itable_init=1,lazy_journal_init=1,root_owner=0:0"
        ];
      };
    }
    // removeAttrs args [
      "nixpkgs"
      "modules"
      "specialArgs"
      "hostSystem"
      "guestSystem"
      "flake"
      "resolution"
      "homeSize"
    ]
  );
}
