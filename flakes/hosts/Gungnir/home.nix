{username, ...}: {
  imports = [../../modules/home/linux];
  home = {
    inherit username;
    homeDirectory = "/home/${username}";
    stateVersion = "26.11";
  };
}
