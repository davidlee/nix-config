;;;; The key bindings that differ from orrery's own. init.lisp loads this after the
;;;; commands it names.
;;;;
;;;; BIND-KEYS adds to the keymaps orrery ships (its src/commands/keymaps.lisp), so
;;;; a default key not in this file works as shipped. Super+Shift+/ shows them all.
;;;;
;;;; To apply an edit from SLY, evaluate its BIND-KEYS form, or load the file. A row
;;;; taken out stays bound until (unbind KEY) or a restart.
(in-package #:orrery-user)

;;;; Modes

(bind-keys shell-mode
  ("Super+backslash" "backslash" toggle-audio-sink)
  ("t" "Super+t" toggle-timeblocks))

;; One visibility toggle, then back to root. Super+h opens it.
(defkeymap (visibility-mode
            :documentation "One show-or-hide toggle, then back to root.")
  ;; Super may still be held from the prefix
  ("f" "l" "Super+f" "Super+l" toggle-floats)
  ("p" "Super+p" toggle-pins)
  ("n" "Super+n" toggle-pad) ; n as Super+n, the free pad
  ("d" "Super+d" show-desktop)
  ("b" "Super+b" toggle-bar)
  ("t" "Super+t" toggle-title-bars)
  ("g" "Super+g" toggle-gaps))

;; One application or project action, then back to root. Super+a opens it.
(defkeymap (project-mode
            :documentation "Launch an application.")
  ("e" "Super+e" open-emacs-window)
  ("t" "Super+t" start-ghostty)
  ("f" "Super+f" find-project-file)
  ("Shift+f" "Super+Shift+f" open-project-files)
  ("p" "Super+p" visit-project)
  ("Shift+p" "Super+Shift+p" edit-projects)
  ("r" "Super+r" reload-project-registry)
  ("a" "Super+a" associate-project)
  ("c" "Super+c" clear-project)
  ("i" "Super+i" inspect-project)
  ("s" "Super+s" setup-project-context)
  ("z" "Super+z" pick-zmx-session))

(defkeymap (emacs-mode
            :documentation "Do emacs things.")
  ("e" "Super+e" visit-emacs-window)
  ("b" "Super+b" pick-desktop)
  ("n" "Super+n" open-emacs-window)
  ("j" "Super+j" open-emacs-journal)
  ;; The project's frame for each, found again by its tag
  ("d" "Super+d" visit-emacs-dired)
  ("f" "Super+f" visit-emacs-find-file)
  ("g" "Super+g" visit-emacs-ripgrep)
  ("t" "Super+t" toggle-timeblocks))

;;;; Root

;; A string heads the rows after it in the key help, Super+Shift+/. Rows under a
;; heading orrery ships join it.
(bind-keys *root-keymap*
  "Modes"
  ("Super+h" visibility-mode) ; h for hide
  ("Super+a" "Super+Alt+p" project-mode)
  ("Super+e" emacs-mode)
  ("Super+Alt+f" find-project-file)

  "Layout"
  ("Super+Shift+b" toggle-title-bars) ; as well as orrery's Super+Ctrl+b

  "Window"
  ("Super+Alt+c" copy-windows) ; beside orrery's Super+c
  ("Super+Alt+b" restore-blocked) ; b for bell; Super+Alt+n shades the others

  "Applications"
  ("Super+Return" start-ghostty)
  ("Super+Shift+Return" start-firefox)
  ("Super+Ctrl+Return" pick-firefox-tab)
  ("Ctrl+Shift+grave" toggle-quick-terminal)
  ("Super+Ctrl+Delete" rescue-terminal)
  ;; Raise or run, as umbriel's apps.toml: cycle an app's windows in a stable
  ;; order, or start it. A window in a hidden pad is passed over, unless the row
  ;; ends in :show: then the pad is shown for it.
  ("Ctrl+Alt+Shift+grave" (raise-or-run "emacs" "emacsclient -n -c"))
  ("Ctrl+Alt+Shift+z" (raise-or-run "dev.zed.Zed" "zed"))
  ("Super+apostrophe" (raise-or-run "com.mitchellh.ghostty" "ghostty"))
  ("Super+Shift+apostrophe" (raise-or-run "com.mitchellh.ghostty" "ghostty" :show))
  ("Ctrl+Alt+Shift+b" (raise-or-run "firefox-devedition" "firefox"))
  ("Super+semicolon" (raise-or-run "kitty" "kitty"))
  ;; TODO: pick one ...
  ("Ctrl+Alt+Shift+e" (raise-or-run "org.kde.dolphin" "dolphin")) ;; meh-e
  ;;("Super+Ctrl+Alt+Shift+e" (raise-or-run "dev.noctalia.luciole" "luciole"))
  ;;("Super+e" (raise-or-run "io.github.lgse.Strata" "strata"))

  "Shell"
  ("Super+space" toggle-vicinae)
  ("Super+Ctrl+comma" toggle-settings)
  ("F9" toggle-dictation) ; TODO check if this still works, doubt it ..
  ("F10" annotate-area)
  ("Ctrl+F10" annotate-screen)

  "Media"
  ("Super+backslash" toggle-audio-sink)

  "Session"
  ("Super+Ctrl+Shift+r" stop) ; *restart* intact from .worktrees/stable

  "Pads"
  ;; Show or hide one. They are defined in init.lisp (DEFINE-APP-PAD).
  ("Ctrl+Alt+Shift+1" (toggle-show-pad "passwords"))
  ("Ctrl+Alt+Shift+2" (toggle-show-pad "music"))
  ("Ctrl+Alt+Shift+3" (toggle-show-pad "signal"))
  ("Ctrl+Alt+Shift+4" (toggle-show-pad "email"))
  ("Ctrl+Alt+Shift+5" (toggle-show-pad "discord"))
  ("Ctrl+Alt+Shift+6" (toggle-show-pad "notes"))
  ("Ctrl+Alt+Shift+0" (toggle-show-pad "clock"))
  ("Super+n" "Ctrl+Alt+Shift+n" (toggle-show-pad "free"))
  ("Super+Shift+n" "Super+Ctrl+Alt+Shift+b" ; hyper-b is easier to press
                   (send-to-pad "free")))
