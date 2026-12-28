# A UTM virtual machine (QEMU backend, Apple Silicon host) 
{
  pkgs, # host package set (aarch64-darwin)
  name,
  image, 
  # What `nix build` is given to produce the image. Naming a flake output here
  # keeps the guest system out of the launcher's own evaluation.
  imageInstallable ? "${builtins.unsafeDiscardOutputDependency image.drvPath}^out",
  imageFile ? "", 
  memory ? 8192, 
  cores ? 0, # 0 = all
  diskSize ? "256G", # how far the disk may grow
  dataDisks ? { },
  resolution ? null, # "WIDTHxHEIGHT" the display opens at; null follows the UTM window
  retina ? true,
  # "Shared" is fastest but dead while a VPN like Mullvad blocks the Mac's
  # local network; "Emulated" goes out through the Mac like any other app.
  networkMode ? "Shared",
  icon ? "linux",
  directory ? "VMs", 
  extraQemuArgs ? [ ],
}:
let
  inherit (pkgs) lib;

  uuidOf =
    seed:
    let
      h = builtins.hashString "sha256" seed;
      part = start: len: builtins.substring start len h;
    in
    lib.toUpper "${part 0 8}-${part 8 4}-4${part 13 3}-8${part 17 3}-${part 20 12}";

  uuid = uuidOf name;
  diskName = "${name}.qcow2";
  dataDiskNames = map (disk: "${disk}.qcow2") (builtins.attrNames dataDisks);

  macHash = builtins.hashString "sha256" "${name}/mac";
  macAddress = "52:54:00:" + lib.concatMapStringsSep ":" (i: builtins.substring i 2 macHash) [ 0 2 4 ];

  # The display's preferred mode, which is what a Wayland compositor picks.
  resolutionArgs = lib.optionals (resolution != null) (
    let
      size = lib.splitString "x" resolution;
    in
    [
      "-global" "virtio-gpu-device.xres=${builtins.elemAt size 0}"
      "-global" "virtio-gpu-device.yres=${builtins.elemAt size 1}"
    ]
  );

  config = {
    Backend = "QEMU";
    ConfigurationVersion = 4;

    Information = {
      Name = name;
      UUID = uuid;
      Icon = icon;
      IconCustom = false;
    };

    System = {
      Architecture = "aarch64";
      Target = "virt";
      CPU = "default";
      CPUFlagsAdd = [ ];
      CPUFlagsRemove = [ ];
      CPUCount = cores;
      ForceMulticore = false;
      MemorySize = memory;
      JITCacheSize = 0;
    };

    QEMU = {
      Hypervisor = true;
      UEFIBoot = true;
      RNGDevice = true;
      BalloonDevice = false;
      TPMDevice = false;
      TSO = false;
      RTCLocalTime = false;
      PS2Controller = false;
      DebugLog = false;
      AdditionalArguments =
        [ "-device" "virtio-balloon-pci,free-page-reporting=on" ] ++ resolutionArgs ++ extraQemuArgs;
    };

    Display = [
      {
        Hardware = "virtio-gpu-gl-pci";
        DynamicResolution = resolution == null;
        NativeResolution = retina;
        UpscalingFilter = "Linear";
        DownscalingFilter = "Linear";
      }
    ];

    Drive = map (imageName: {
      Identifier = uuidOf "${name}/${imageName}";
      ImageName = imageName;
      ImageType = "Disk";
      Interface = "VirtIO";
      InterfaceVersion = 1;
      ReadOnly = false;
    }) ([ diskName ] ++ dataDiskNames);

    Network = [
      {
        Mode = networkMode;
        Hardware = "virtio-net-pci";
        MacAddress = macAddress;
        IsolateFromHost = false;
        PortForward = [ ];
      }
    ];

    Sound = [ { Hardware = "intel-hda"; } ];
    Serial = [ ];

    Input = {
      UsbBusSupport = "3.0";
      UsbSharing = false;
      MaximumUsbShare = 3;
    };

    Sharing = {
      ClipboardSharing = true;
      DirectoryShareMode = "None";
      DirectoryShareReadOnly = false;
    };
  };

  utmApp = "${pkgs.utm}/Applications/UTM.app";

  plist = pkgs.writeText "${name}-config.plist" (lib.generators.toPlist { escape = true; } config);

  spec = pkgs.writeText "${name}-utm.json" (
    builtins.toJSON {
      inherit name uuid directory imageInstallable imageFile diskName diskSize plist;
      dataDisks = lib.mapAttrsToList (disk: options: {
        name = "${disk}.qcow2";
        inherit (options) size;
        mkfs = options.mkfs or null;
      }) dataDisks;
      app = utmApp;
      efiVars = "${utmApp}/Contents/Resources/qemu/edk2-arm-vars.fd";
    }
  );
in
pkgs.writers.writeNuBin name
  {
    makeWrapperArgs = [
      "--add-flags" "${spec}"
      "--prefix" "PATH" ":" (lib.makeBinPath [ pkgs.qemu-utils pkgs.utm ])
    ];
  }
  ''
    def build-image [spec: record] {
      let out = ^nix build --no-link --print-out-paths $spec.imageInstallable
      let out = $out | str trim
      if ($spec.imageFile | is-empty) { $out } else { $out | path join $spec.imageFile }
    }

    def write-system-disk [spec: record, disk: path] {
      ^qemu-img convert -O qcow2 (build-image $spec) $disk
      ^qemu-img resize $disk $spec.diskSize
    }

    def write-data-disk [disk: record, target: path] {
      let raw = $"($target).raw"
      ^qemu-img create -q -f raw $raw $disk.size
      if $disk.mkfs != null { run-external ...$disk.mkfs $raw }
      ^qemu-img convert -O qcow2 $raw $target
      rm $raw
    }

    def create [spec: record, bundle: path] {
      let staging = $"($bundle).partial"
      rm -rf $staging
      let data = $staging | path join Data
      mkdir $data

      write-system-disk $spec ($data | path join $spec.diskName)
      for disk in $spec.dataDisks {
        write-data-disk $disk ($data | path join $disk.name)
      }

      open --raw $spec.efiVars | save --raw ($data | path join efi_vars.fd)
      open --raw $spec.plist | save --raw ($staging | path join config.plist)
      mv $staging $bundle
    }

    def status [spec: record] {
      let result = ^utmctl status $spec.uuid | complete
      if $result.exit_code == 0 { $result.stdout | str trim } else { "unregistered" }
    }

    def reimage [spec: record, bundle: path] {
      if (status $spec) not-in [ "stopped" "unregistered" ] {
        error make { msg: "The VM is running; shut it down before replacing its system disk." }
      }
      let disk = [ $bundle Data $spec.diskName ] | path join
      let fresh = $"($disk).partial"
      rm -f $fresh
      write-system-disk $spec $fresh
      mv -f $fresh $disk
    }

    # UTM reads config.plist once, when it loads the bundle, so a changed one
    # only takes effect after UTM restarts.
    def sync-config [spec: record, bundle: path] {
      let target = $bundle | path join config.plist
      if (open --raw $target) == (open --raw $spec.plist) { return }
      let running = ^utmctl list | lines | skip 1 | where { |vm| $vm !~ ' stopped ' }
      if ($running | is-not-empty) {
        print "The VM's settings have changed; shut down every UTM VM and run this again to apply them."
        return
      }
      print "applying changed VM settings (restarts UTM)"
      open --raw $spec.plist | save --raw --force $target
      ^osascript -e 'quit app "UTM"'
      for _ in 1..30 {
        if (^pgrep -x UTM | complete).exit_code != 0 { return }
        sleep 1sec
      }
      error make { msg: "UTM did not quit; quit it by hand and run this again." }
    }

    def start [spec: record] {
      # A bundle UTM has not seen before takes a moment to show up.
      for _ in 1..60 {
        match (status $spec) {
          "unregistered" => { sleep 1sec }
          "stopped" => { ^utmctl start $spec.uuid; return }
          _ => { return }
        }
      }
      error make { msg: "UTM has not picked the VM up; start it from the UTM window." }
    }

    def main [spec_file: path, action?: string] {
      if $action not-in [ null "reimage" ] {
        error make { msg: $"unknown action '($action)'; the only one is 'reimage'" }
      }
      let spec = open $spec_file
      let bundle = [ $env.HOME $spec.directory $"($spec.name).utm" ] | path join
      if not ($bundle | path exists) {
        print $"creating ($bundle)"
        create $spec $bundle
      } else {
        if $action == "reimage" {
          print $"replacing the system disk of ($bundle)"
          reimage $spec $bundle
        }
        sync-config $spec $bundle
      }
      ^/usr/bin/open -a $spec.app $bundle
      start $spec
    }
  ''
