# editor.emacs: Emacs from flakes/emacs (on PATH and as the services.emacs
# daemon) and EDITOR/VISUAL. Its own file: README § Emacs. Listed in
# ../editor.nix.
{
  name = "emacs";
  homeManager = {
    config,
    pkgs,
    lib,
    inputs,
    ...
  }: let
    # From flakes/emacs, not built against this host's pkgs: the same
    # derivation the ~/.config/emacs devshell runs.
    emacsOutputs = inputs.emacs.packages.${pkgs.stdenv.hostPlatform.system};
    emacs = config.emacsPackage;
    available = import ../available.nix lib;
  in {
    # Defaults to the build without EWM. compositor.ewm sets the build with
    # it, so the daemon and the EWM session run one derivation (IMP-076).
    options.emacsPackage = lib.mkOption {
      type = lib.types.package;
      inherit (emacsOutputs) default;
      description = "The Emacs on PATH and run by services.emacs.";
    };

    config = {
      home.packages =
        [
          emacs
        ]
        # Nested compositor for Emacs; its elisp is already in `emacs`.
        ++ lib.optional (emacsOutputs ? emskin) emacsOutputs.emskin
        ++ (with pkgs; [
          emacsclient-commands
          zmx # session restore (IMP-001)
          vips
          mediainfo
          poppler-utils
          # gnumake
          (texliveBasic.withPackages (ps:
            with ps; [
              latexmk
              wrapfig
              ulem
              capt-of
              collection-fontsrecommended
            ]))
        ])
        ++ available pkgs [pkgs.emacs-all-the-icons-fonts];

      home.sessionVariables = {
        EDITOR = "emacsclient -c";
        VISUAL = "emacsclient -c";
      };

      # The daemon lives and dies with the graphical session: PGTK Emacs exits
      # when its compositor goes, so it starts (and restarts) only once the
      # compositor has imported WAYLAND_DISPLAY / UMBRIEL_SOCKET into systemd.
      # Requisite stops Restart=on-failure reviving it while the session is down.
      services = {
        emacs = {
          client.enable = true;
          enable = true;
          package = emacs;
          startWithUserSession = "graphical";
        };
      };
      # In an EWM session Emacs is the compositor (ewm.service) and holds the
      # default server socket, so this daemon is skipped there. Not Conflicts=:
      # that is symmetric, and the session target starting this unit would stop
      # ewm. ewm-session imports XDG_CURRENT_DESKTOP=ewm before the target.
      systemd.user.services.emacs.Unit = {
        Requisite = ["graphical-session.target"];
        ConditionEnvironment = "!XDG_CURRENT_DESKTOP=ewm";
      };

      # $XDG_DATA_HOME/sly: the SLY this Emacs loads, at a path that survives
      # package updates. A Lisp image outside Emacs (orrery's session init)
      # loads sly/slynk/slynk.asd from here, so its slynk matches SLY's.
      xdg.dataFile.sly.source = pkgs.runCommand "sly-of-emacs" {} ''
        set -- ${emacs.deps}/share/emacs/site-lisp/elpa/sly-*
        [ $# -eq 1 ] && [ -f "$1/slynk/slynk.asd" ] || {
          echo "expected one sly-*/slynk/slynk.asd in emacs deps, found: $*" >&2
          exit 1
        }
        ln -s "$1" $out
      '';
    };
  };
}
