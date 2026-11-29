{ config, pkgs, ... }:

{
  programs.git = {
    enable = true;
    settings.user = {
      name = "Dan";
      email = "gilmour890@gmail.com";
    };
    signing = {
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAyMF4IlwH6a3oc6m5vjZxVUAaA8wGoy+dF8TXKEvU/p gilmour890@gmail.com";
      signByDefault = true;
    };
    settings = {
      gpg = {
        format = "ssh";
      };
    };
  };
}
