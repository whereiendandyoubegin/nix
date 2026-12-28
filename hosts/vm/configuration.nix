{ config, lib, pkgs, ... }:
let
  yzx = lib.getExe' config.home-manager.users.dan.programs.yazelix.package "yzx";
in
{
  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_GB.UTF-8";
  console.keyMap = "uk";

  users.users.dan = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    shell = pkgs.nushell;
  };
  security.sudo.wheelNeedsPassword = false;

  programs.niri.enable = true;
  services.greetd = {
    enable = true;
    settings = rec {
      initial_session = {
        user = "dan";
        command = "${pkgs.niri}/bin/niri-session";
      };
      default_session = initial_session;
    };
  };

  environment.etc."niri/config.kdl".source = pkgs.runCommand "niri-config.kdl" { } ''
    substitute ${pkgs.niri.src}/resources/default-config.kdl $out \
      --replace-fail 'Open a Terminal: alacritty" { spawn "alacritty"; }' \
        'Open a Terminal: rio" { spawn "rio"; }
    Mod+Y hotkey-overlay-title="Open Yazelix" { spawn "${yzx}" "launch"; }'
    # The display is the MacBook's retina panel (resolution in flake.nix).
    echo 'output "Virtual-1" { scale 2; }' >> $out
  '';

  services.speechd.enable = false;

  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  environment.systemPackages = import ./packages.nix { inherit pkgs; };

  nix.settings = {
    trusted-users = [ "root" "dan" ];
    substituters = [
      "https://yazelix.cachix.org"
      "https://nix-community.cachix.org"
      "https://fenix.cachix.org"
      "https://helix.cachix.org"
    ];
    trusted-public-keys = [
      "yazelix.cachix.org-1:ZgxIjQvaP0VTWL8Racx27mpUNzDJ97xC2y7QWYjmGNM="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "fenix.cachix.org-1:ecJhr+RdYEdcVgUkjruiYhjbBloIEGov7bos90cZi0Q="
      "helix.cachix.org-1:ejp9KQpR1FBI2onstMQ34yogDm4OgU2ru6lIwPvuCVs="
    ];
  };

  system.stateVersion = "27.05";
}
