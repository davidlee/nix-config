;;;; Every key binding: the modes, then the root keymap. init.lisp loads this
;;;; after the commands it names.
;;;;
;;;; *ROOT-KEYMAP* is defined whole here, so orrery's default root keys do not
;;;; show through: a key not in this file is not bound. The modes orrery ships
;;;; (resize, shape, selection, split, group, the switcher) are used as shipped.
;;;;
;;;; To apply an edit from SLY, evaluate its DEFKEYMAP form, or load the file.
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
  ("t" (apply-rule tabbed))
  ("h" (apply-rule share-h))
  ("v" (apply-rule share-v))
  ("m" (apply-rule master-stack))
  ("o" (apply-rule overlay))
  ("s" (apply-rule run-h)) ; root-only: refused below the root
  ("a" (apply-rule accordion)))

;;;; Root

;; A string heads the rows after it in the key help, Super+Shift+/ (root-keys.lisp).
(define-headed-keymap *root-keymap*
  "Focus"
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

  "Move"
  ("Super+Shift+Left" (move-then-tail :left))
  ("Super+Shift+Right" (move-then-tail :right))
  ("Super+Shift+Up" (move-then-tail :top))
  ("Super+Shift+Down" (move-then-tail :bottom))

  "Modes"
  ("Super+s" split-mode)
  ("Super+g" group-mode)
  ("Super+slash" start-span)
  ("Super+r" resize-mode)
  ("Super+p" shape-mode)
  ("Super+o" layout-rule-mode)
  ("Super+Shift+comma" shell-mode)
  ("Super+Escape" *passthrough-keymap*)

  "Layout"
  ("Super+z" promote)
  ("Super+Shift+z" demote)
  ("Super+w" cycle-rule)
  ("Super+Shift+w" cycle-root-rule)
  ("Super+t" toggle-share) ; Move into layout submap
  ("Super+Shift+s" strip)
  ("Super+Shift+r" cycle-column-width)

  "Window"
  ("Super+q" close-window)
  ("Super+f" toggle-fullscreen)
  ("Super+m" toggle-maximized)
  ("Super+Shift+m" minimise)
  ("Super+Alt+m" restore-last)
  ("Super+Alt+Shift+m" detach-minimised)
  ("Super+Alt+n" (minimise-tier :others))
  ("Super+Alt+Shift+n" (minimise-tier :all))
  ("Super+d" detach-window)
  ("Super+c" "Super+Alt+c" copy-windows)
  ("Super+v" paste-windows) ; with nothing copied, opens the window picker

  "Layer"
  ("Super+l" toggle-floating)
  ("Super+Shift+l" "Super+Alt+l" focus-other-layer) ; Alt: easier because home row mods
  ("Super+Ctrl+l" pin)
  ;; Hide or show a tier (orrery SL-035): this context's floats, the pins, the pad.
  ("Super+F1" (toggle-show-tier :floats))
  ("Super+F2" (toggle-show-tier :pinned))
  ("Super+F3" (toggle-show-tier :pad))

  "Context"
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
  ;; By number, as workspaces: Super+N switches, Super+Shift+N moves the
  ;; focused window there (you stay).
  ("Super+1" (switch-context 1))
  ("Super+2" (switch-context 2))
  ("Super+3" (switch-context 3))
  ("Super+4" (switch-context 4))
  ("Super+5" (switch-context 5))
  ("Super+6" (switch-context 6))
  ("Super+7" (switch-context 7))
  ("Super+8" (switch-context 8))
  ("Super+9" (switch-context 9))
  ("Super+Shift+1" (move-focused-window 1))
  ("Super+Shift+2" (move-focused-window 2))
  ("Super+Shift+3" (move-focused-window 3))
  ("Super+Shift+4" (move-focused-window 4))
  ("Super+Shift+5" (move-focused-window 5))
  ("Super+Shift+6" (move-focused-window 6))
  ("Super+Shift+7" (move-focused-window 7))
  ("Super+Shift+8" (move-focused-window 8))
  ("Super+Shift+9" (move-focused-window 9))

  "Pickers"
  ("Super+x" pick-command)
  ("Super+Shift+slash" root-keys-mode) ; every key here, until the next key
  ("Super+j" pick-context-panel)
  ("Super+Shift+t" pick-tree-panel)

  "Chrome"
  ("Super+b" toggle-bar)
  ("Super+Shift+b" toggle-title-bars)
  ("Super+Ctrl+b" toggle-context-title-bars)
  ("Super+Shift+g" toggle-gaps)

  "Pointer"
  ("Super+MouseLeft" "Super+Alt+MouseLeft" drag-under-pointer)
  ("Super+Shift+MouseLeft" drag-to-other-layer)
  ("Super+MouseRight" drag-resize)

  "Wheel"
  ;; Or a touchpad's scroll. Shift turns an up-and-down wheel sideways,
  ;; as applications do.
  ("Super+WheelUp" previous-context)
  ("Super+WheelDown" next-context)
  ("Super+Ctrl+WheelUp" carry-to-previous-context)
  ("Super+Ctrl+WheelDown" carry-to-next-context)
  ("Super+WheelLeft" "Super+Shift+WheelUp" focus-left)
  ("Super+WheelRight" "Super+Shift+WheelDown" focus-right)
  ("Super+Ctrl+WheelLeft" "Super+Ctrl+Shift+WheelUp" move-left)
  ("Super+Ctrl+WheelRight" "Super+Ctrl+Shift+WheelDown" move-right)

  "Applications"
  ("Super+Return" start-ghostty)
  ("Super+Shift+Return" start-firefox)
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
  ("Super+Ctrl+Alt+Shift+e" (raise-or-run "dev.noctalia.luciole" "luciole"))
  ("Super+e" (raise-or-run "io.github.lgse.Strata" "strata"))

  "Shell"
  ("Super+space" toggle-vicinae)
  ("Super+Alt+space" toggle-launcher)
  ("Super+Ctrl+comma" toggle-settings)
  ("F9" toggle-dictation) ; TODO check if this still works, doubt it ..
  ("F10" annotate-area)
  ("Ctrl+F10" annotate-screen)
  ("Print" screenshot-area)
  ("Ctrl+Print" screenshot)

  "Media"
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

  "Session"
  ("Ctrl+Alt+Delete" open-session-panel)
  ("Super+Ctrl+Shift+l" lock-session)
  ("Super+Ctrl+p" toggle-display-power)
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
