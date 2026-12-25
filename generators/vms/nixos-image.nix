{
  pkgs, 
  nixos,
  name,
  espSize ? 512, 
  compress ? true, 
}:
let
  inherit (pkgs) lib;
  inherit (nixos) config;
  inherit (nixos.pkgs.stdenv.hostPlatform) efiArch;

  toplevel = config.system.build.toplevel;
  closure = pkgs.closureInfo { rootPaths = [ toplevel ]; };

  systemdBoot = "${config.systemd.package}/lib/systemd/boot/efi/systemd-boot${efiArch}.efi";
  inherit (config.system.boot.loader) ukiFile;

  hashOf = seed: builtins.hashString "sha256" "${name}/${seed}";
  uuidOf =
    seed:
    let
      part = start: len: builtins.substring start len (hashOf seed);
    in
    "${part 0 8}-${part 8 4}-4${part 13 3}-8${part 17 3}-${part 20 12}";
in
pkgs.runCommand "${name}.qcow2"
  {
    nativeBuildInputs = with pkgs; [
      e2fsprogs
      gnutar
      gptfdisk
      mtools
      nix
      qemu-utils
    ];

    __structuredAttrs = true;
    unsafeDiscardReferences.out = true;
  }
  ''
    mib=$((1024 * 1024))
    espStart=$mib
    espBytes=$((${toString espSize} * mib))
    rootStart=$((espStart + espBytes))
    rootBytes=$((($(cat ${closure}/total-nar-size) * 2 / mib + 1024) * mib))

    truncate -s $((rootStart + rootBytes + mib)) disk.raw
    sgdisk --clear --disk-guid=${uuidOf "disk"} \
      --new=1:$((espStart / 512)):$((rootStart / 512 - 1)) \
      --typecode=1:EF00 --change-name=1:ESP --partition-guid=1:${uuidOf "esp"} \
      --new=2:$((rootStart / 512)):$(((rootStart + rootBytes) / 512 - 1)) \
      --typecode=2:8300 --change-name=2:nixos --partition-guid=2:${uuidOf "root"} \
      disk.raw > /dev/null

    export MTOOLS_SKIP_CHECK=1 SOURCE_DATE_EPOCH=315532800
    esp=disk.raw@@$espStart
    mformat -i $esp -F -v ESP -N ${builtins.substring 0 8 (hashOf "esp")} -T $((espBytes / 512)) ::
    mmd -i $esp ::/EFI ::/EFI/BOOT ::/EFI/systemd ::/EFI/Linux
    mcopy -i $esp ${systemdBoot} ::/EFI/BOOT/BOOT${lib.toUpper efiArch}.EFI
    mcopy -i $esp ${systemdBoot} ::/EFI/systemd/systemd-boot${efiArch}.efi
    mcopy -i $esp ${config.system.build.uki}/${ukiFile} ::/EFI/Linux/${ukiFile}

    mkdir -p root/nix/store root/nix/var/nix/profiles root/etc
    NIX_STATE_DIR=$PWD/root/nix/var/nix \
      nix-store --option use-sqlite-wal false --load-db < ${closure}/registration
    rm root/nix/var/nix/db/reserved
    ln -s ${toplevel} root/nix/var/nix/profiles/system-1-link
    ln -s system-1-link root/nix/var/nix/profiles/system
    touch root/etc/NIXOS

    tar --create --owner=0 --group=0 --numeric-owner --mtime=@1 \
      --transform 'flags=rSh;s|~nix~case~hack~[[:digit:]]\+||g' \
      -C root --no-recursion nix nix/store --recursion nix/var etc \
      --verbatim-files-from --files-from ${closure}/store-paths \
      | mke2fs -q -F -t ext4 -L nixos -U ${uuidOf "root"} -d - \
        -E offset=$rootStart,hash_seed=${uuidOf "root"},lazy_itable_init=1,lazy_journal_init=1,root_owner=0:0 \
        disk.raw $((rootBytes / 1024))K

    qemu-img convert -f raw -O qcow2 -W \
      ${lib.optionalString compress "-c -o compression_type=zstd"} disk.raw $out
  ''
