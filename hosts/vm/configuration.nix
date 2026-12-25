{ pkgs, ... }:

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
      --replace-fail 'Open a Terminal: alacritty" { spawn "alacritty"; }' 'Open a Terminal: rio" { spawn "rio"; }'
  '';

  services.speechd.enable = false;

  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  environment.systemPackages = import ./packages.nix { inherit pkgs; };

  system.stateVersion = "27.05";
}
