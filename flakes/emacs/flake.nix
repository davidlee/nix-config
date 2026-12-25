{
  description = "dl's wrapped Emacs — the manual package list, as a flake";

  # Split out of pub so pub (jailed agents) carries no emacs-overlay. Owns its
  # pins: consumers should not `follows` them, so every devshell shares one
  # build. The host imports ./emacs.nix directly with its own pkgs.
  inputs = {
    emacs-overlay.url = "github:nix-community/emacs-overlay";
    # The overlay's own pin: nix-community's cache builds emacs-git against
    # it, so Emacs comes from the cache rather than compiling locally.
    nixpkgs.follows = "emacs-overlay/nixpkgs";
    # Nested Wayland compositor for Emacs: its elisp joins the package list
    # and its binary is re-exported, both from this one pin so they match.
    emskin.url = "github:davidlee/emskin";
    # Emacs Wayland Manager: its elisp and compositor module, built for this
    # Emacs (a dynamic module must match the Emacs that loads it).
    ewm = {
      url = "git+https://codeberg.org/ezemtsov/ewm";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Firefox control under EWM: its elisp joins the package list here; its
    # extension and native messaging host reach Firefox through the root
    # flake's input of the same name (features/compositor.nix).
    foxmacs = {
      url = "github:adisbladis/foxmacs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Excalidraw on Emacs Canvas: elisp plus a Cairo/Pango module built
    # against this Emacs. Needs Emacs 32 (the canvas image type).
    excali-mode.url = "github:davidlee/excali-mode/nix-flake";
  };

  outputs = {
    nixpkgs,
    emacs-overlay,
    emskin,
    ewm,
    foxmacs,
    excali-mode,
    ...
  }: let
    systems = ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];
    forAll = f:
      nixpkgs.lib.genAttrs systems (system:
        f (import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [emacs-overlay.overlays.default];
        }));
  in {
    packages = forAll (pkgs: let
      inherit (pkgs.stdenv.hostPlatform) isLinux system;
      # ewm = null: the build without EWM.
      wrap = ewm: import ./emacs.nix {inherit pkgs emskin ewm foxmacs excali-mode;};
    in
      rec {
        emacs = wrap null;
        default = emacs;
      }
      # Linux-only, and absent when `just isolation` stubs the input. Only
      # hosts that select compositor.ewm build it.
      // pkgs.lib.optionalAttrs (isLinux && ewm ? overlays) {
        emacs-ewm = wrap ewm;
      }
      // pkgs.lib.optionalAttrs (isLinux && emskin ? packages) {
        emskin = emskin.packages.${system}.default;
      });
  };
}
