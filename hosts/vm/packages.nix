{ pkgs, ... }:

with pkgs; [
  rio fuzzel wl-clipboard nyxt

  git github-cli helix yazi

  tmux htop btop tree
  jq yq ripgrep fd fzf bat less
  wget curl rsync
  zoxide starship fastfetch

  unzip zip
]
