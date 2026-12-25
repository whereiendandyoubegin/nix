# A UTM virtual machine (QEMU backend, Apple Silicon host) 
{
  pkgs, # host package set (aarch64-darwin)
  name,
  image, 
  imageFile ? "", 
  memory ? 8192, 
  cores ? 0, # 0 = all
  diskSize ? "256G", # how far the disk may grow  dataDisks ? { },
  retina ? true,
  dynamicResolution ? true,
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
      AdditionalArguments = [ "-device" "virtio-balloon-pci,free-page-reporting=on" ] ++ extraQemuArgs;
    };

    Display = [
      {
        Hardware = "virtio-gpu-gl-pci";
        DynamicResolution = dynamicResolution;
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
        Mode = "Shared";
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
      inherit name uuid directory imageFile diskName diskSize plist;
      dataDisks = lib.mapAttrsToList (disk: options: {
        name = "${disk}.qcow2";
        inherit (options) size;
        mkfs = options.mkfs or null;
      }) dataDisks;
      imageDrv = builtins.unsafeDiscardOutputDependency image.drvPath;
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
      let out = ^nix build --no-link --print-out-paths $"($spec.imageDrv)^out"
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
      } else if $action == "reimage" {
        print $"replacing the system disk of ($bundle)"
        reimage $spec $bundle
      }
      ^/usr/bin/open -a $spec.app $bundle
      start $spec
    }
  ''
