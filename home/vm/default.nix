{ lib, ... }:

{
  imports = [
    ../shared/shell.nix
    ../shared/terminal.nix
    ../shared/yazelix.nix
    ../shared/browser.nix
  ];

  home.shellAliases.ns = lib.mkForce "sudo nixos-rebuild switch --flake ~/cloned/nix#vm";

  home.stateVersion = "26.11";
}
