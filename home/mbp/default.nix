{ pkgs, inputs, lib, ... }: {
  imports = [
    ../shared/git.nix
    ../shared/terminal.nix
    ../shared/editor.nix
    ../shared/shell.nix
    ../shared/yazelix.nix
    ./rift.nix
  ];

  ## I am able to set touch id to auth ssh, but I need to write a script for this
  ## TODO: implement ssh auth through touch id
  # programs.ssh.settings."*".SecurityKeyProvider = "/usr/lib/ssh-keychain.dylib";
  
  home.shellAliases.ns = lib.mkForce ''sudo darwin-rebuild switch --flake "/Users/dan/cloned/nix#mbp"'';

  programs.yazelix.config.rio.text = ''
    option-as-alt = "Left"
  '';

  services.rift.enable = true;

  programs.aichat = {
    enable = true;
    settings = {
      model = "dan-nix:qwen3:14b";
      clients = [
        {
          type = "openai-compatible";
          name = "dan-nix";
          api_base = "http://dan-nix:11434/v1";
          api_key = "ollama";
          models = [
            { name = "qwen3:14b"; max_input_tokens = 16384; }
            { name = "nomic-embed-text"; type = "embedding"; default_chunk_size = 1000; max_batch_size = 50; }
          ];
        }
      ];
      rag_embedding_model = "dan-nix:nomic-embed-text";
    };
  };

  home.stateVersion = "26.05";
  home.packages = with pkgs; [
    git python3 llvm lld ninja tree 
    whois curl jq yq ast-grep fd fzf
    less wget discordo
    spotatui unzip unrar zip uv
    usbutils ffmpeg btop 
    python3Packages.python-lsp-server
    clang-tools clang openssl screen 
    nix-fast-build age sops codex
    concord-tui exercism tailscale
    
    inputs.fenix.packages.${system}.stable.completeToolchain
    inputs.claude-code-nix.packages.${system}.default
    inputs.freerdp-src.packages.${system}.default
  
  ];
}
