# What Gungnir is: a UTM guest on a Mac (DEC-019). No hardware binding,
# so one disk boots under UTM's QEMU or Apple backend and on another Mac.
_: {
  boot = {
    # The fallback path (EFI/BOOT/BOOTAA64.EFI) needs no NVRAM entry, so
    # the disk boots wherever it is attached.
    loader.efi.canTouchEfiVariables = false;
    initrd.availableKernelModules = ["virtio_pci" "virtio_blk" "virtio_scsi" "virtio_net" "virtio_gpu" "xhci_pci" "usbhid"];
  };

  fileSystems = {
    "/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/disk/by-label/boot";
      fsType = "vfat";
      options = ["fmask=0077" "dmask=0077"];
    };
    # UTM's shared directory, tag "share": virtiofs under the Apple
    # backend, 9p (VirtFS) under QEMU. Only one exists at a time; nofail
    # and automount keep the absent one from blocking boot. Drop the
    # unused one when QUE-004 settles the backend.
    "/mnt/share" = {
      device = "share";
      fsType = "virtiofs";
      options = ["nofail" "x-systemd.automount"];
    };
    "/mnt/share-9p" = {
      device = "share";
      fsType = "9p";
      options = ["trans=virtio" "version=9p2000.L" "nofail" "x-systemd.automount"];
    };
  };

  zramSwap.enable = true; # no swap partition to size or move

  # Guest agents. spice-vdagentd: clipboard and resize under QEMU (the
  # per-session agent does not run under a non-GNOME Wayland session,
  # EVD-006). qemuGuest: host-side shutdown and status. Both idle under
  # the Apple backend.
  services = {
    spice-vdagentd.enable = true;
    qemuGuest.enable = true;
  };
}
