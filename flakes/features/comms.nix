# Comms features, in projection order. Shape: README § Feature tree.
{lib, ...}: let
  available = import ./available.nix lib;
in [
  {
    name = "chat";
    platforms = lib.platforms.linux;
    homeManager = {pkgs, ...}: {
      # programs.zoom-us.enable = true;
      # available: discord is x86_64-linux only (DEC-132).
      home.packages = available pkgs (with pkgs; [
        beeper
        signal-desktop
        signal-cli
        qrencode # for signal-cli

        discord
        element-desktop
        # zotero
        # slack
      ]);
    };
  }

  {
    name = "mail";
    platforms = lib.platforms.linux;
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        thunderbird-latest
      ];
    };
  }

  {
    name = "feeds";
    homeManager = {pkgs, ...}: let
      # Vendored C deps: cargoSetupHook's system-lib mode fails this recipe
      # (ISS-028, probe in workarounds/default.nix).
      russ = pkgs.russ.overrideAttrs {dontCargoUseSystemLibs = true;};
    in {
      home.packages = available pkgs (with pkgs; [
        ## text readers
        circumflex

        ## feeds, content / social
        russ # RSS
        # tuir # reddit - BROKEN
        tut # mastodon
        tuisky # bluesky
        wiki-tui # wikipedia
        # slack-term
        rssguard
      ]);
    };
  }
]
