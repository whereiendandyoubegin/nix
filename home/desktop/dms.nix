{ config, pkgs, inputs, lib, ... }:

let
  registry = inputs.dms-registry;
in
{
  programs.dank-material-shell = {
    enable = true;
    systemd.enable = true;

    package = (
      (inputs.dank-material-shell.lib.mkDmsShell pkgs).override {
        extraQtPackages = with pkgs.kdePackages; [ qt5compat qtwebsockets ];
      }
    ).overrideAttrs (old: {
      preCheck = (old.preCheck or "") + ''
        export TMPDIR="$(mktemp -d /tmp/dms-tests.XXXXXX)"
      '';
    });

    settings = {
      configVersion = 29;
      currentThemeName = "dynamic";

      barConfigs = [
        {
          id = "default";
          name = "Main Bar";
          enabled = true;
          position = 0;
          screenPreferences = [ "all" ];
          leftWidgets = [ "launcherButton" "workspaceSwitcher" "focusedWindow" ];
          centerWidgets = [
            { id = "music"; mediaSize = 3; }
            "clock"
            "weather"
          ];
          rightWidgets = [
            "systemTray"
            "clipboard"
            "cpuUsage"
            "memUsage"
            "notificationButton"
            "controlCenterButton"
          ];
          fontScale = 2;
          innerPadding = 8;
          spacing = 8;
        }
      ];
    };
  };

  xdg.configFile."DankMaterialShell/themes" = {
    source = "${registry}/themes";
    recursive = true;
  };
}
