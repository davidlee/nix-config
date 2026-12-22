_: {
  system.stateVersion = "26.11"; # set at first install; never change it after
  services.displayManager.defaultSession = "river"; # preselected at the greeter
  imports = [
    ./machine.nix
    ../../modules/nixos # the base (DEC-027)
  ];
}
