{lib, ...}: {
  boot = {
    #
    # loader
    #
    loader = {
      systemd-boot.enable = true;
      # A default: a machine without writable EFI variables (a VM disk that
      # moves between hosts) sets false (DEC-019).
      efi.canTouchEfiVariables = lib.mkDefault true;

      systemd-boot = {
        configurationLimit = 7;
        consoleMode = "auto";
      };
    };

    # drop to a rescue shell when stage 1 fails
    kernelParams = ["boot.shell_on_fail"];

    # plymouth = {
    #   enable = true;
    # };
  }; # /boot
}
