{ pkgs, ... }:

{
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;
    host = "0.0.0.0";
    loadModels = [ "qwen3:14b" "qwen3:4b" "nomic-embed-text" ];
    syncModels = false;
    environmentVariables.OLLAMA_CONTEXT_LENGTH = "16384";
  };

  services.tailscale.enable = true;

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 11434 ];
}
