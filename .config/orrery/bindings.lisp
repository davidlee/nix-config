;;;; Every key binding: the modes, then the root keymap. init.lisp loads this
;;;; after the commands it names.
;;;;
;;;; *ROOT-KEYMAP* is defined whole here, so orrery's default root keys do not
;;;; show through: a key not in this file is not bound. The modes orrery ships
;;;; (resize, shape, selection, split, group, the switcher) are used as shipped.
;;;;
;;;; To apply an edit from SLY, load the whole file. DEFKEYMAP resets its
;;;; keymap, so evaluating that form alone drops the keys the loops below it add.
(in-package #:orrery)

;;;; Modes

;; stuff the shell provides
(defkeymap (shell-mode)
  ("space" leave-keymap)
  ("Super+l" toggle-control-center)
  ("Super+Shift+u" "Shift+u" toggle-dnd)
  ("Super+c" "c" toggle-clipboard)
  ("Super+Ctrl+m" "Ctrl+m" "m" reset-mic-volume)
  ("Super+backslash" "backslash" toggle-audio-sink)
  ("Super+b" "b" toggle-bar)
  ("Super+comma" "comma" toggle-settings)
  ("Super+Alt+l" "l" lock-session)
  ("Super+Ctrl+p" "p" toggle-display-power)
  ("Super+y" "y" toggle-wallpaper)
  ("Super+u" "u" toggle-notifications))

;; Super+o, one-shot: the next key sets the layout rule of the selection's
;; container, or groups a selected run under it (APPLY-RULE in commands.lisp).
(defkeymap (layout-rule-mode)
  ("space" leave-keymap)
  ("t" (lambda () (apply-rule 'tabbed)))
  ("h" (lambda () (apply-rule 'share-h)))
  ("v" (lambda () (apply-rule 'share-v)))
  ("m" (lambda () (apply-rule 'master-stack)))
  ("o" (lambda () (apply-rule 'overlay)))
  ("s" (lambda () (apply-rule 'run-h))) ; root-only: refused below the root
  ("a" (lambda () (apply-rule 'accordion))))

;;;; Root

(defkeymap *root-keymap*
  ;; FOCUS. Super+Shift+arrows move: see the loop below.
  ("Super+Left" focus-left)
  ("Super+Right" focus-right)
  ("Super+Up" focus-up)
  ("Super+Down" focus-down)
  ("Super+Alt+Left" reach-left)
  ("Super+Alt+Right" reach-right)
  ("Super+Alt+Up" reach-up)
  ("Super+Alt+Down" reach-down)
  ("Super+Home" focus-previous)
  ("Super+End" focus-next)
  ("Super+Shift+Home" swap-previous)
  ("Super+Shift+End" swap-next)
  ("Super+period" focus-next-sibling)
  ("Super+comma" focus-previous-sibling)
  ("Super+i" select-parent)
  ("Super+Shift+i" select-child)
  ("Super+Tab" switch-window)
  ("Super+Shift+Tab" swap-last)

  ;; MODES
  ("Super+s" split-mode)
  ("Super+g" group-mode)
  ("Super+slash" start-span)
  ("Super+r" resize-mode)
  ("Super+p" shape-mode)
  ("Super+o" layout-rule-mode)
  ("Super+Shift+comma" shell-mode)
  ("Super+Escape" *passthrough-keymap*)

  ;; LAYOUT
  ("Super+z" promote)
  ("Super+Shift+z" demote)
  ("Super+w" cycle-rule)
  ("Super+Shift+w" cycle-root-rule)
  ("Super+t" toggle-share) ; Move into layout submap
  ("Super+Shift+s" strip)
  ("Super+Shift+r" cycle-column-width)

  ;; WINDOW
  ("Super+q" close-window)
  ("Super+f" toggle-fullscreen)
  ("Super+m" toggle-maximized)
  ("Super+Shift+m" minimise)
  ("Super+Alt+m" restore-last)
  ("Super+Alt+Shift+m" detach-minimised)
  ("Super+Alt+n" (minimise-tier others))
  ("Super+Alt+Shift+n" (minimise-tier all))
  ("Super+d" detach-window)
  ("Super+c" "Super+Alt+c" copy-windows)
  ("Super+v" paste-windows) ; with nothing copied, opens the window picker

  ;; LAYER
  ("Super+l" toggle-floating)
  ("Super+Shift+l" "Super+Alt+l" focus-other-layer) ; Alt: easier because home row mods
  ("Super+Ctrl+l" pin)
  ;; Hide or show a tier (orrery SL-035): this context's floats, the pins, the pad.
  ("Super+F1" toggle-show-floats)
  ("Super+F2" toggle-show-pinned)
  ("Super+F3" toggle-show-pad-tier)

  ;; CONTEXT. By number: see the loop below.
  ("Super+Next" next-context)
  ("Super+Prior" previous-context)
  ("Super+Shift+Next" carry-to-next-context)
  ("Super+Shift+Prior" carry-to-previous-context)
  ("Super+Ctrl+Shift+Next" move-to-next-context)
  ("Super+Ctrl+Shift+Prior" move-to-previous-context)
  ("Super+Ctrl+Next" swap-context-next)
  ("Super+Ctrl+Prior" swap-context-previous)
  ("Super+Alt+Next" attach-to-next-context)
  ("Super+Alt+Prior" attach-to-previous-context)
  ("Super+grave" last-context)
  ("Super+Ctrl+r" prompt-rename-context)
  ("Super+Ctrl+o" attach-orphans)
  ("Super+Ctrl+Shift+q" close-context)

  ;; PICKERS
  ("Super+x" pick-command)
  ("Super+j" pick-context-panel)
  ("Super+Shift+t" pick-tree-panel)

  ;; CHROME
  ("Super+b" toggle-bar)
  ("Super+Shift+b" toggle-title-bars)
  ("Super+Ctrl+b" toggle-context-title-bars)
  ("Super+Shift+g" toggle-gaps)

  ;; POINTER
  ("Super+MouseLeft" "Super+Alt+MouseLeft" drag-under-pointer)
  ("Super+Shift+MouseLeft" drag-to-other-layer)
  ("Super+MouseRight" drag-resize)

  ;; WHEEL, or a touchpad's scroll. Shift turns an up-and-down wheel sideways,
  ;; as applications do.
  ("Super+WheelUp" previous-context)
  ("Super+WheelDown" next-context)
  ("Super+Ctrl+WheelUp" carry-to-previous-context)
  ("Super+Ctrl+WheelDown" carry-to-next-context)
  ("Super+WheelLeft" "Super+Shift+WheelUp" focus-left)
  ("Super+WheelRight" "Super+Shift+WheelDown" focus-right)
  ("Super+Ctrl+WheelLeft" "Super+Ctrl+Shift+WheelUp" move-left)
  ("Super+Ctrl+WheelRight" "Super+Ctrl+Shift+WheelDown" move-right)

  ;; APPLICATIONS. Raise or run, and pads: see the loops below.
  ("Super+Return" start-ghostty)
  ("Super+Shift+Return" start-firefox)
  ("Ctrl+Shift+grave" toggle-quick-terminal)
  ("Super+Ctrl+Delete" rescue-terminal)

  ;; SHELL
  ("Super+space" toggle-vicinae)
  ("Super+Alt+space" toggle-launcher)
  ("Super+Ctrl+comma" toggle-settings)
  ("F9" toggle-dictation) ; TODO check if this still works, doubt it ..
  ("F10" annotate-area)
  ("Ctrl+F10" annotate-screen)
  ("Print" screenshot-area)
  ("Ctrl+Print" screenshot)

  ;; MEDIA
  ("Super+backslash" toggle-audio-sink)
  ("XF86AudioRaiseVolume" raise-volume)
  ("XF86AudioLowerVolume" lower-volume)
  ("XF86AudioMute" toggle-mute)
  ("XF86AudioMicMute" toggle-mic-mute)
  ("XF86AudioPlay" "XF86AudioPause" toggle-playback)
  ("XF86AudioPrev" previous-track)
  ("XF86AudioNext" next-track)
  ("XF86MonBrightnessUp" raise-brightness)
  ("XF86MonBrightnessDown" lower-brightness)

  ;; SESSION
  ("Ctrl+Alt+Delete" open-session-panel)
  ("Super+Ctrl+Shift+l" lock-session)
  ("Super+Ctrl+p" toggle-display-power)
  ("Super+Ctrl+Shift+r" stop) ; *restart* intact from .worktrees/stable

  ;; PADS
  ("Super+Shift+n" "Super+Ctrl+Alt+Shift+b" ; hyper-b is easier to press
   (lambda () (send-to-pad "free"))))

;;;; Root keys whose command takes an argument. Loops over lambdas until orrery
;;;; IMP-019 gives bindings arguments; then each becomes rows in the form above.

(loop for (key side) in '(("Super+Shift+Left" :left) ("Super+Shift+Right" :right)
                          ("Super+Shift+Up" :top) ("Super+Shift+Down" :bottom))
      do (let ((side side))
           (bind key (lambda () (move-then-tail side)))))

;; Contexts by number, as workspaces: Super+N switches, Super+Shift+N
;; moves the focused window there (you stay). FOCUSED-WINDOW is internal:
;; MOVE-WINDOW takes the window before the destination, so a destination alone
;; cannot be passed.
(loop for n from 1 to 9
      do (let ((n n))
           (bind (format nil "Super+~D" n) (lambda () (switch-context n)))
           (bind (format nil "Super+Shift+~D" n)
                 (lambda () (move-window (orrery.commands::focused-window) n)))))

;; Raise or run, as umbriel's apps.toml: cycle an app's windows in a stable
;; order, or start it. A window in a hidden pad is passed over, unless the row
;; ends in :show: then the pad is shown for it.
(loop for (key app-id command pads)
        in '(("Ctrl+Alt+Shift+grave" "emacs" "emacsclient -n -c")
             ("Ctrl+Alt+Shift+z" "dev.zed.Zed" "zed")
             ("Super+apostrophe" "com.mitchellh.ghostty" "ghostty")
             ("Super+Shift+apostrophe" "com.mitchellh.ghostty" "ghostty" :show)
             ("Ctrl+Alt+Shift+b" "firefox-devedition" "firefox")
             ("Super+semicolon" "kitty" "kitty")

             ;; TODO: pick one ...
             ("Ctrl+Alt+Shift+e" "org.kde.dolphin" "dolphin") ;; meh-e
             ("Super+Ctrl+Alt+Shift+e" "dev.noctalia.luciole" "luciole")
             ("Super+e" "io.github.lgse.Strata" "strata"))
      do (let ((app-id app-id) (command command) (pads (or pads :skip)))
           (bind key (lambda () (raise-or-run app-id command pads)))))

;; Show or hide a pad. The pads are defined in init.lisp (DEFINE-APP-PAD).
(loop for (key pad) in '(("Ctrl+Alt+Shift+1" "passwords")
                         ("Ctrl+Alt+Shift+2" "music")
                         ("Ctrl+Alt+Shift+3" "signal")
                         ("Ctrl+Alt+Shift+4" "email")
                         ("Ctrl+Alt+Shift+5" "discord")
                         ("Ctrl+Alt+Shift+6" "notes")
                         ("Ctrl+Alt+Shift+0" "clock")
                         ("Ctrl+Alt+Shift+n" "free")
                         ("Super+n" "free"))
      do (let ((pad pad))
           (bind key (lambda () (toggle-show-pad pad)))))
