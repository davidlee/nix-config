{
  pkgs,
  emskin,
  ewm,
  foxmacs,
  excali-mode,
}: let
  # Xwidgets (embedded WebKit browser). Costly: the stock emacs-git-pgtk is
  # in the nix-community cache; this override is not, so true rebuilds Emacs
  # from source on every emacs-overlay bump (and adds webkitgtk).
  withXwidgets = true;

  emacsPackage =
    if pkgs.stdenv.hostPlatform.isDarwin
    then
      pkgs.emacs-macport.overrideAttrs (old: {
        postInstall = ''
          ${old.postInstall or ""}
          # HACK: Mac Port 30.2.50's init_activation_policy expects this icon
          # path outside the app bundle, but Nix installs it only inside the
          # bundle. Missing it causes NSImageCacheException on GUI startup.
          # Revisit after emacs-macport/nixpkgs updates: remove when upstream
          # fixes the lookup or installs this path, and test bin/emacs GUI.
          iconDir="$out/share/emacs/${old.version}/mac/Emacs.app/Contents/Resources"
          mkdir -p "$iconDir"
          ln -s "$out/Applications/Emacs.app/Contents/Resources/Emacs.icns" "$iconDir/Emacs.icns"
        '';
      })
    # Emacs master (32.0.50): excali-mode needs its canvas image type.
    # emacs-overlay's mkGitEmacs forces withXwidgets = false, masking the
    # nixpkgs default that NixOS/nixpkgs#512124 re-enabled for Emacs != 30,
    # hence the override. Overriding to false yields the stock derivation.
    # The patch forces a source build either way; drop it once upstream
    # fixes canvas-refresh for the Cairo image copy (`img->cr_surface').
    else
      (pkgs.emacs-git-pgtk.override {inherit withXwidgets;}).overrideAttrs (old: {
        patches = (old.patches or []) ++ [./patches/canvas-refresh-cr-surface.patch];
      });

  emacsPackages = pkgs.emacsPackagesFor emacsPackage;
in
  emacsPackages.emacsWithPackages (
    epkgs: let
      hunk-notes = epkgs.trivialBuild {
        pname = "hunk-notes";
        version = "unstable-2026-10-09";
        src = pkgs.fetchFromGitHub {
          owner = "ArthurHeymans";
          repo = "emacs-hunk-notes";
          rev = "ba37f3d70927c028e5c15a0982cacac99279434d";
          hash = "sha256-sg2ZAiwB71Zi11P/uuzEdI4yXKiYmRLookHl7MX/Nbc=";
        };
        packageRequires = [epkgs.magit epkgs.transient];
      };
      # # EAF embeds X11/Wayland GUI apps; it is Linux-only (its build
      # # pulls libinput/libevdev/udev). Skip it entirely on Darwin.
      # #
      # # nixpkgs' emacs-application-framework derivation omits the
      # # `reinput' Wayland focus-forwarder helper. EAF requires it
      # # whenever Emacs runs natively on Wayland (Sway/Hyprland +
      # # pgtk); without it the python side aborts with SIGABRT as
      # # soon as a buffer takes focus.  See core/view.py around the
      # # `current_desktop in ["sway","Hyprland"]' branch.
      # eaf-with-reinput =
      #   (epkgs.emacs-application-framework.override {
      #     enabledApps = with epkgs; [
      #       eaf-browser
      #       eaf-pdf-viewer
      #       eaf-image-viewer
      #     ];
      #   }).overrideAttrs
      #   (old: {
      #     nativeBuildInputs = (old.nativeBuildInputs or []) ++ [pkgs.pkg-config];
      #     buildInputs =
      #       (old.buildInputs or [])
      #       ++ (with pkgs; [
      #         libinput
      #         libevdev
      #         udev
      #       ]);
      #     preBuild = ''
      #       ${old.preBuild or ""}
      #       # Upstream bug in reinput/main.c: it calls
      #       # `libinput_device_unref(dev)' on a device borrowed from
      #       # `libinput_event_get_device()'.  That function returns a
      #       # non-owning pointer, so the unref drops the refcount below
      #       # zero; libinput_unref(li) then walks freed memory and
      #       # SIGSEGVs in evdev_device_remove.  Strip the bogus unref.
      #       substituteInPlace reinput/main.c \
      #         --replace-fail $'\t\tlibinput_device_unref(dev);' ""
      #       echo "Compiling EAF reinput helper..."
      #       cc -O2 -o reinput/reinput reinput/main.c \
      #         $(pkg-config --cflags --libs libinput libevdev libudev) \
      #         -lpthread
      #     '';
      #     postInstall = ''
      #       ${old.postInstall or ""}
      #       LISPDIR=$(echo $out/share/emacs/site-lisp/elpa/eaf-*)
      #       install -Dm755 reinput/reinput "$LISPDIR/reinput/reinput"
      #     '';
      #   });
    in
      # Packages Emacs' own `package-vc` mechanism installs at runtime
      # (declared in custom-vars.el's `package-vc-selected-packages`),
      # NOT managed here: eaf, ghostel, lambda-line, claude-code-ide,
      # combobulate, nano/nano-emacs, eca, and others with a `:vc`
      # use-package stanza. Nix has no store path for these; they live
      # under ~/.emacs.d/elpa and must stay writable.
      with epkgs;
        [
          ace-window
          agent-shell
          aggressive-indent
          apheleia
          atomic-chrome
          all-the-icons
          avy
          beacon
          breadcrumb
          buffer-terminator
          cape
          compile-angel
          consult
          consult-eglot
          consult-notes
          copy-as-format
          corfu
          crux
          dash
          deadgrep
          denote
          denote-explore
          denote-org
          diff-hl
          diminish
          dired-collapse
          dired-list
          dired-sidebar
          dired-subtree
          dired-toggle
          diredfl
          direnv
          dirvish
          doom-themes
          dumb-jump
          dwim-shell-command
          editorconfig
          elfeed
          elisp-demos
          embark
          embark-consult
          envrc
          eros
          expand-region
          expreg
          typst-ts-mode
          git-link
          git-modes
          go-mode
          goto-chg
          gptel
          grip-mode
          helpful
          highlight-defined
          highlight-numbers
          highlight-quoted
          hl-todo
          hydra
          iedit
          jinx
          json-mode
          kind-icon
          kirigami
          leaf
          ligature
          magit
          marginalia
          markdown-mode
          markdown-preview-mode
          markdown-toc
          meow
          meow-tree-sitter
          minuet
          move-text
          nano-agenda
          nano-modeline
          nano-theme
          nerd-icons
          nerd-icons-completion
          nerd-icons-dired
          nix-mode
          olivetti
          orderless
          org-bullets
          org-gcal
          org-modern
          org-ql
          org-roam
          org-review
          org-srs
          org-alert
          org-notify
          outline-indent

          package-lint
          package-lint-flymake
          persp-mode
          tmr
          australia-holidays
          magit-filenotify
          hunk-notes
          kkp # kitty protocol for terminal emacs
          flycheck # checker library, fed to flymake via flymake-flycheck
          flymake-flycheck
          flyover

          # for org-iw
          relint
          undercover

          # pi-coding-agent
          popper
          posframe
          powerthesaurus
          prescient
          puni
          quick-sdcv
          rainbow-delimiters
          rainbow-mode
          ready-player
          rg
          s
          shackle
          smudge
          solaire-mode
          spacious-padding
          suggest
          super-save
          slim-mode
          telephone-line
          tempel
          transient
          transpose-frame
          treemacs
          treesit-auto
          treesit-fold
          undo-fu
          undo-fu-session
          vertico
          vertico-prescient
          visual-regexp-steroids
          vterm-toggle
          vundo
          wgrep
          ws-butler
          yaml-mode
          just-mode
          zoom-window
          gptel-agent
          gptel-inline
          macher
          roc-ts-mode
          standard-themes
          gruvbox-theme
          molokai-theme
          nushell-ts-mode
          markdown-preview-eww
          sly

          # Grammars for modes that error or warn without them.  Nu config
          # files are edited outside language-specific devshells; Janet's
          # toolchain comes from project devshells, its grammar from here.
          (treesit-grammars.with-grammars (grammars: [
            grammars.tree-sitter-nu
            grammars.tree-sitter-janet-simple
          ]))
          popterm
          org-mcp
          emcp
          mcp
          tldr
          dogears
          elpher # gopher / gemini
          geiser
          geiser-guile
          # nushell-ts-babel
        ]
        ++ pkgs.lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin) [
          #eaf-with-reinput
          # Not on darwin: mac port 30.2.50's package--description-file (a C
          # primitive) mis-strips package names ending in a bare digit —
          # "comment-dwim-2-<ver>" becomes "comment-dwim-pkg.el", so tar-mode
          # can't find the descriptor ("Wrong type argument: arrayp, nil").
          # Fixed by Emacs 31.1 (linux). Move up once macport passes it.
          comment-dwim-2
        ]
        # Elisp client for emskin (its binary is packages.emskin, same input).
        # Loaded by desktop/dl-emskin.el. Absent when `just isolation` stubs it.
        ++ pkgs.lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin && emskin ? lib) [
          (emskin.lib.mkEmacsPackage epkgs)
        ]
        # EWM's elisp and compositor module (ewm-core.so), built against this
        # Emacs. Its NixOS session runs this same derivation, and its launcher
        # requires and starts ewm itself. Absent when ewm is null (the plain
        # build, flake.nix) or `just isolation` stubs it.
        ++ pkgs.lib.optionals (pkgs.stdenv.hostPlatform.isLinux && ewm ? overlays) [
          ((ewm.overlays.default pkgs pkgs).ewm.override {inherit emacsPackage;})
        ]
        # foxmacs: Firefox control from Emacs, usable only under EWM. Loaded
        # by desktop/dl-foxmacs.el; its extension and host come from features/compositor.nix.
        ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
          (foxmacs.lib.emacsOverlay epkgs epkgs).foxmacs
        ]
        # excali-mode: Excalidraw drawings on Emacs Canvas (Emacs 32 only, so
        # not the darwin macport). Loaded by apps/dl-excali.el.
        ++ pkgs.lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin && excali-mode ? lib) [
          (excali-mode.lib.mkEmacsPackage epkgs)
        ]
        ++ (with pkgs; [ditaa])
  )
