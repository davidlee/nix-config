;;;; SLY:  (load "~/.config/orrery/init.lisp")

;; shutup with redefinition warnings
;; Only from SLY: as the session WM, orrery is already loaded, and reloading
;; it in a live session can stall river (orrery ISS-003).
(unless (find-package "ORRERY")
  (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
    (asdf:load-system "orrery")))
(in-package #:orrery) ; TODO: probably something else

;; Load the default binds to reset the keymap to them at the REPL. Off: the
;; system has already loaded this file, and a hardcoded checkout can be a
;; generation behind the image, which fails silently (the new FOCUS hands
;; PLAN-NEIGHBOUR a run where the old one takes a window: nothing moves).
;; Resolve it through the image's own system if it is ever wanted again.
;; (load (asdf:system-relative-pathname "orrery" "src/commands/commands.lisp"))

(load (merge-pathnames "extend.lisp" *load-pathname*))
(load (merge-pathnames "commands.lisp" *load-pathname*))

;;;; Style: chrome sizes, colours and fonts (orrery DEC-036). These are
;;;; orrery's shipped values (ORRERY.WM:DEFAULT-STYLE), written out so they can
;;;; be edited. SET-STYLE shows at once, so a one-off needs no reload:
;;;;   (set-style :selection-colour "#b8bb26")
;;;;   (set-style :rings (list (make-ring :width 2 :focused "#fe8019"
;;;;                                    :unfocused "#3c3836")))
;;;; Editing a value below and reloading this file makes it stick. Two things
;;;; live elsewhere: :float-shadow has its own helper just above, and a
;;;; container's :bar-height param (and accordion's :strip-height) beats
;;;; :bar-height here.

(set-style
 :inner-gap 20 :nested-gap 0
 :padding '(8 8 8 8)          ; top right bottom left

 :rings (list (make-ring :width 1 :reserved-p nil :focused "#d5772099")
              (make-ring :width 1 :reserved-p nil :focused "#d5772077")
              (make-ring :width 2 :reserved-p nil :focused "#d5772055")
              (make-ring :width 2 :reserved-p nil :focused "#d5772033"))

 :inner-border '(:width 1 :focused "#555544" :unfocused "#343434")
 :outer-border '(:width 3 :reserved-p nil :focused "#282828" :unfocused "#282828")
 :container-border 1   ; leave out for none

 ;; ^ the border around each window, innermost first. FOCUSED is the focused
 ;;   window's colour, UNFOCUSED every other one's; with no ring width or no
 ;;   colour a band is skipped but still counted. An unreserved ring draws in
 ;;   the gap outside the window; :reserved-p t instead takes its width from
 ;;   the window, so its content shrinks. () for no border at all.
 :bar-height 22              ; a title or folded strip; 0 collapses it
 :title-bars t               ; gives every visible tiled window a title

 :tab-focused '("#d58600" "#555544")   ; a shared tab bar: (fill text) for the
 :tab-active '("#303540" "#666666")    ;   focused tab, the container's active
 :tab-inactive '("#282828" "#555555")  ;   window, and every other one

 :bar-focused '("#d58600" "#ffffff")   ; a title or folded strip, same three
 :bar-active '("#303540" "#666666")    ;   cases as the tabs
 :bar-inactive '("#282828" "#999988")
 :bar-minimised '("#4a2f2a" "#b89890") ; a minimised window's bar or tab

 :bar-border "#555544"        ; the 1px line inside a bar, and the focused
                                        ;   window's inner border
 :selection-width 3
 :selection-colour "#00bbff"

 :font-family "ZedMono Nerd Font Mono Extd"
 :font-size 18

 :float-offset '(16 16)       ; where a new float lands, from its predecessor
 :float-margin 32)            ; how much of a clamped float stays on screen

(setf *double-click-interval* 220) ; ms: a double-click on a title (default 300)

;;;; Personal keys, ported from ~/.config/umbriel/keybinds. The default keymap
;;;; already has the media, brightness, lock, display power and screenshot
;;;; keys (orrery IMP-070).

(define-shell-commands
  (start-ghostty "ghostty" "Start a terminal, ghostty.")
  (start-kitty "kitty" "Start a terminal, kitty.")
  (start-firefox "firefox" "Start a browser, firefox.")
  (toggle-vicinae "vicinae toggle" "Show vicinae's launcher, or hide it.")
  (toggle-launcher "noctalia msg panel-toggle launcher" "Toggle noctalia's launcher.")
  (toggle-clipboard "noctalia msg panel-toggle clipboard" "Toggle noctalia's clipboard history.")
  (open-session-panel "noctalia msg panel-open session" "Open noctalia's session panel.")
  (toggle-settings "noctalia msg settings-toggle" "Toggle noctalia's settings.")
  (toggle-wallpaper "noctalia msg panel-toggle wallpaper" "Toggle noctalia's wallpaper panel.")
  (toggle-control-center "noctalia msg panel-toggle control-center" "Toggle noctalia's control centre.")
  (toggle-notifications "noctalia msg panel-toggle control-center notifications"
                        "Toggle noctalia's notifications.")
  (toggle-dnd "noctalia msg notification-dnd-toggle" "Toggle do-not-disturb.")
  (reset-mic-volume "noctalia msg mic-volume-set 100" "Set the microphone volume to 100%.")
  (toggle-audio-sink "~/.config/umbriel/scripts/toggle-audio-sink"
                     "Switch the default sink between speakers and headphones.")
  (toggle-dictation "~/.local/bin/dictate toggle" "Start or stop streaming dictation.")
  (annotate-area "~/.config/umbriel/scripts/screenshot area"
                 "Capture a region and annotate it in satty.")
  (annotate-screen "~/.config/umbriel/scripts/screenshot screen"
                   "Capture the screen and annotate it in satty.")
  (show-clock "ghostty --title=CLOCK -e clock-rs --fmt \"%d %b\" -c \"#ff7700\""
              "Open a clock window.")
  (toggle-quick-terminal "ghostty +toggle-quick-terminal"
                         "Toggle ghostty's quick terminal.")
  (rescue-terminal "systemd-run --user --scope --slice=session.slice --quiet kitty --class emergency-htop -o initial_window_width=120c -o initial_window_height=40c -e htop"
                   "htop in session.slice, which oom.nix protects from app.slice hogs.")
  ;; Pickers over orrery's control socket (orrery SL-011).
  (pick-context "orrery contexts | noctalia dmenu | orrery switch-context -"
                "Pick a context in noctalia and switch to it.")
  (pick-window "orrery windows | noctalia dmenu | orrery attach-window -"
               "Pick a window in noctalia and attach it to the current context.")
  ;; The tree on demand (orrery IDE-009), a prototype: `$ orrery tree`'s own
  ;; lines, shown as they are. A window line already carries its `@id` in the
  ;; text, so there is no tab: noctalia shows a line's subtitle only when the
  ;; line has one (launcher_panel.cpp:380), and one line a row reads as text.
  ;; FOCUS-WINDOW takes a designator only, so the id comes back out of the
  ;; picked line: `@` and everything up to the next space, last one in the line
  ;; (ids are nanoids, `src/model/ids.lisp`, so no numeric pattern fits, and a
  ;; title may hold an `@` of its own before the id). A picked container line
  ;; has no id, and the context line's is the context's, so nothing focuses.
  ;; Escape closes it.
  (pick-tree
   "orrery --json tree | jq -r '.[].text' | noctalia dmenu | grep -o '@[^ ]*' | tail -1 | xargs -r orrery focus-window"
   "Show the current context's tree in noctalia; pick a window to focus it."))

;; Pickers in orrery's noctalia plugin, `orrery/picker`, shipped in orrery's
;; contrib/noctalia (orrery SL-042). noctalia's `orrery` source points at the
;; stable checkout's copy, so the plugin moves with the orrery that runs. Each
;; kind's source and action are the plugin's defaults; "preview" opens the wide
;; panel with the selected item's image beside the list.
(define-shell-commands
  (pick-window-panel
   "noctalia msg panel-open orrery/picker:pick-preview '{\"kind\":\"window\",\"preview\":true}'"
   "Pick a window in orrery's noctalia panel, attach it to the current context and
focus it; one the context already holds is just focused.")
  (pick-context-panel
   "noctalia msg panel-open orrery/picker:pick-preview '{\"kind\":\"context\",\"preview\":true}'"
   "Pick a context in orrery's noctalia panel and switch to it.")
  (pick-tree-panel
   "noctalia msg panel-open orrery/picker:pick-preview '{\"kind\":\"tree\",\"preview\":true}'"
   "Show the current context's tree in orrery's noctalia panel; pick a window to focus
it, or press Delete to detach it from the context."))

;; A window clipboard, a prototype: copy the selection's windows, or the
;; focused one, then attach them in another context without the picker. One
;; key pastes when the clipboard holds a window, else opens the picker. Paste
;; empties it. A window closed since the copy is dropped. Reaches
;; SELECTED-RUN-WINDOWS and FOCUSED-WINDOW: promotion candidates.
(defvar *window-clipboard* '()
  "The windows COPY-WINDOWS took, for PASTE-WINDOWS.")

(defcommand copy-windows ()
  "Copy the selected windows, or else the focused one, for PASTE-WINDOWS."
  (setf *window-clipboard*
        (or (orrery.commands::selected-run-windows)
            (remove nil (list (orrery.commands::focused-window))))))

(defcommand paste-windows ()
  "Attach the copied windows to the current context and focus the first, then
empty the clipboard. With nothing copied, pick a window in the panel instead."
  (let ((windows (remove-if-not (lambda (window) (member window (wm-windows *wm*)))
                                *window-clipboard*)))
    (setf *window-clipboard* '())
    (if windows
        (progn (mapc #'attach-window windows)
               (focus-window (first windows)))
        (pick-window-panel))))

;; Drag to the other destination, a prototype (orrery SL-040): the drag starts
;; with Super+MouseRight's mid-drag flip already made. Super+Shift+MouseLeft is to
;; it as Super+Alt+MouseLeft is to a swap. Shift held during any drag would need
;; a change in orrery.
(defcommand drag-to-other-layer ()
  "Drag the window under the pointer to the other layer: a whole float is placed
where it is dropped, and a tile becomes a float. Super+MouseRight switches back."
  (when (drag-under-pointer)
    (drag-resize)))

(bind "Super+Shift+MouseLeft" 'drag-to-other-layer)

;; Key help for modes (orrery IDE-029), a prototype. While a mode in
;; *KEY-HELP-MODES* is up, the panel of ./noctalia/keys (`orrery-config/keys`)
;; lists its binds: the keys, the command, and the command's first doc line. The
;; panel never takes the keyboard. orrery has no hook on a mode change, so
;; ENTER-MODE and LEAVE-MODE are wrapped (sb-int:encapsulate): a missing
;; extension point.
;; JSON-OBJECT reaches into orrery.model for orrery's JSON writer, as the
;; picker requests could. Each change spawns a `noctalia msg`; two in quick
;; succession may arrive out of order (IMP-008's feed would not).
(defparameter *key-help-modes* '(resize-mode shape-mode selection-mode shell-mode)
  "The modes whose binds show in orrery's noctalia key-help panel.")

;; DEFKEYMAP takes no docstring, so the modes' docs are set here; the panel
;; shows them under its header.
(setf (documentation 'resize-mode 'variable) "Grow or shrink the selection by its edges."
      (documentation 'shape-mode 'variable) "Reshape the selection's container: rotate, mirror, equalise, unwrap."
      (documentation 'selection-mode 'variable) "Extend the selection over its siblings, then group them under a rule."
      (documentation 'shell-mode 'variable) "One shell toggle, then back to root.")

(defvar *key-help-shown* nil
  "The mode the key-help panel shows, or NIL when it is closed.")

(defvar *mode-changing* nil
  "True inside a wrapped mode change, so the change it nests is not shown alone.")

(defun key-help-summary (target)
  "The first sentence of TARGET's documentation, on one line, or NIL."
  (let ((doc (and (symbolp target) (documentation target 'function))))
    (when doc
      (let ((line (substitute #\Space #\Newline doc)))
        (subseq line 0 (let ((end (search ". " line))) (and end (1+ end))))))))

(defun key-help-binds (keymap)
  "KEYMAP's binds as JSON objects, one per target in the order first bound,
each with every key bound to it."
  (let ((keys (keymap-keys keymap)))
    (flet ((target (key) (keymap-lookup keymap key)))
      (loop for target in (remove-duplicates (mapcar #'target keys) :from-end t)
            collect (orrery.model::json-object
                     "keys" (map 'vector #'key-string
                                 (remove target keys :key #'target :test-not #'eq))
                     "command" (and (symbolp target) (string-downcase target))
                     "summary" (key-help-summary target))))))

(defun key-help-json (mode)
  "MODE, a keymap symbol, as the key-help panel's JSON."
  (let ((keymap (symbol-value mode)))
    (com.inuoe.jzon:stringify
     (orrery.model::json-object
      "name" (string-downcase mode)
      "doc" (documentation mode 'variable)
      "exit" (string-downcase (keymap-exit keymap))
      "binds" (coerce (key-help-binds keymap) 'vector)
      "cancel" (map 'vector #'key-string (and (keymap-cancel-p keymap) *cancel-keys*))))))

(defun show-key-help (seat)
  "Open, update or close the key-help panel for SEAT's mode, when it changed."
  (let ((mode (find (seat-keymap seat) *key-help-modes*)))
    (unless (eq mode *key-help-shown*)
      (setf *key-help-shown* mode)
      (handler-case
          (uiop:launch-program
           (if mode
               (list "noctalia" "msg" "panel-open" "orrery-config/keys:keys" (key-help-json mode))
               (list "noctalia" "msg" "panel-close" "orrery-config/keys:keys"))
           :output nil :error-output nil)
        (error (condition) (warn "orrery key help: ~A" condition))))))

(defun show-key-help-after (function seat &rest arguments)
  "Call FUNCTION, a mode change, on SEAT and ARGUMENTS, then show SEAT's mode."
  (if *mode-changing*
      (apply function seat arguments)
      (multiple-value-prog1 (let ((*mode-changing* t))
                              (apply function seat arguments))
        (show-key-help seat))))

(dolist (name '(enter-mode leave-mode))
  (sb-int:unencapsulate name 'key-help)
  (sb-int:encapsulate name 'key-help 'show-key-help-after))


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

(defkeymap (layout-mode)
  ("space" leave-keymap)) ; TODO: set layouts - vhscm ..

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; KEY BINDINGS
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; (bind "Super+Control+Shift+e" 'exit-session)
(bind "Ctrl+Alt+Delete" 'open-session-panel)
(bind "Ctrl+Shift+grave" 'toggle-quick-terminal)

(bind "Super+Ctrl+Delete" 'rescue-terminal)
(bind "Super+Return" 'start-ghostty)
(bind "Super+Shift+Return" 'start-firefox)
(bind "Super+space" 'toggle-vicinae)
(bind "Super+Alt+space" 'toggle-launcher)
(bind "Super+Ctrl+comma" 'toggle-settings)
;; Super+Home and Super+End are focus-previous and focus-next already, in the
;; default keymap this file loads.

(bind "F9" 'toggle-dictation) ; TODO check if this still works, doubt it ..
(bind "F10" 'annotate-area)
(bind "Ctrl+F10" 'annotate-screen)

(bind "Super+backslash" 'toggle-audio-sink)

(bind "Super+Shift+b" 'toggle-title-bars)
(bind "Super+Ctrl+b" 'toggle-context-title-bars)

(bind "Super+l" 'toggle-floating)
;; a mode's keys are not looked up in the root keymap
(bind "Super+l" 'toggle-floating :keymap 'selection-mode)
(bind "Super+l" 'toggle-floating :keymap 'shape-mode)
(bind "Super+Shift+l" 'focus-other-layer)
(bind "Super+Ctrl+l" 'pin)

;; Hide or show a tier (orrery SL-035): this context's floats, the pins, the pad.t
(bind "Super+F1" 'toggle-show-floats)
(bind "Super+F2" 'toggle-show-pinned)
(bind "Super+F3" 'toggle-show-pad-tier)

(bind "Super+c" 'copy-windows)
(bind "Super+Alt+c" 'copy-windows)
(bind "Super+v" 'paste-windows) ; was pick-window-panel, which it falls back to

(bind "Super+Shift+r" 'cycle-column-width)
(bind "Super+Shift+t" 'pick-tree-panel)
(bind "Super+Ctrl+Shift+r" 'stop) ;; *restart* intact from .worktrees/stable
(bind "Super+j" 'pick-context-panel)
(bind "Super+t" 'toggle-share) ; Move into layout submap
(bind "Super+Shift+s" 'strip)
(bind "Super+Shift+g" 'toggle-gaps)

(bind "Super+p" 'shape-mode)
(bind "Super+o" 'layout-rule-mode) ; replaces the default Super+o shape-mode

;; Super+w (cycle-rule) steps through *RULES*; overlay is reached by Super+o o.
;; Also the rule a new cell's root starts with is the first, unchanged.
(setf *rules* (remove 'overlay *rules*))
(bind "Super+q" 'close-window)
(bind "Super+Shift+m" 'minimise)
(bind "Super+Alt+m" 'restore-last)
(bind "Super+Alt+Shift+m" 'detach-minimised)

;; (bind "Super+k" 'start-kitty);

(bind "Super+Shift+comma" 'shell-mode)

;; REDEFINE KEYMAP - stop leakage from defaults
;;(defkeymap *root-keymap*)

;; Lambdas until orrery IMP-019.
(loop for (key side) in '(("Super+Shift+Left" :left) ("Super+Shift+Right" :right)
                          ("Super+Shift+Up" :top) ("Super+Shift+Down" :bottom))
      do (let ((side side))
           (bind key (lambda () (move-then-tail side)))))

;; Contexts by number, as workspaces: Super+N switches, Super+Shift+N
;; moves the focused window there (you stay). Lambdas until orrery IMP-019
;; gives bindings arguments. FOCUSED-WINDOW is internal: MOVE-WINDOW takes the
;; window before the destination, so a destination alone cannot be passed.
(loop for n from 1 to 9
      do (let ((n n))
           (bind (format nil "Super+~D" n) (lambda () (switch-context n)))
           (bind (format nil "Super+Shift+~D" n)
                 (lambda () (move-window (orrery.commands::focused-window) n)))))

;; Raise or run, as umbriel's apps.toml: cycle an app's windows in a stable
;; order, or start it. A window in a hidden pad is passed over, unless the row
;; ends in :show: then the pad is shown for it. Lambdas until orrery IMP-019.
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

;; Per-application scratchpads (orrery SL-030). A pad is a hidden context
;; holding one app's window, floated at BOX: (x y width height) as fractions
;; of the screen, *DEFAULT-PAD-BOX* when left out. Its key toggles it: shown
;; over the current context, or hidden again. A shown pad that is empty
;; launches COMMAND, and the next window MATCH (or APP-ID) accepts lands in
;; it. A window opened before its pad existed is not claimed: focus it and
;; run (send-to-pad "music") from the REPL.
;; An app id's case varies with the toolkit and with Wayland or XWayland, so
;; an app pad matches its app ids ignoring case. BOX left out (or NIL) means
;; *DEFAULT-PAD-BOX*.
(defmacro define-app-pad (name app-ids command &optional box)
  "Define the pad NAME for the application COMMAND launches: it claims a window
whose app id is one of APP-IDS (a string or a list), case ignored, floated at
BOX."
  `(define-pad ,name :command ,command :box ,box
     :match (let ((app-ids ',(uiop:ensure-list app-ids)))
              (lambda (window)
                (member (window-app-id window) app-ids :test #'string-equal)))))

(define-app-pad "music" "spotify" "spotify" '(1/8 1/8 3/4 3/4))
(define-app-pad "passwords" ("1password" "com.onepassword.OnePassword") "1password"
  '(1/4 1/6 1/2 2/3))
(define-app-pad "signal" "signal" "signal-desktop" '(2/8 2/8 3/5 3/5))
(define-app-pad "email" "com-fastmail-fastmail" "fastmail" '(2/8 2/8 3/5 3/5))
(define-app-pad "discord" "discord" "discord" '(2/8 2/8 3/5 3/5))
(define-app-pad "notes" "com.system76.CosmicEdit" "cosmic-edit" '(2/8 2/8 3/5 3/5))
(define-app-pad "clock" "clock.clock.clock" "~/.local/bin/clock" '(1/5 1/5 1/5 1/5))
;; "free" has no definition: it launches nothing and claims nothing, and holds
;; whatever (send-to-pad "free") puts there.

;; Lambdas until orrery IMP-019.
(loop for (key pad) in '(("Ctrl+Alt+Shift+1" "passwords")
                         ("Ctrl+Alt+Shift+2" "music")
                         ("Ctrl+Alt+Shift+3" "signal")
                         ("Ctrl+Alt+Shift+4" "email")
                         ("Ctrl+Alt+Shift+5" "discord")
                         ("Ctrl+Alt+Shift+6" "notes")
                         ("Ctrl+Alt+Shift+0" "clock")
                         ("Ctrl+Alt+Shift+n" "free")
                         ("Super+n" "free")
                         )
      do (let ((pad pad))
           (bind key (lambda () (toggle-show-pad pad)))))
(bind "Super+Ctrl+Alt+Shift+b" (lambda () (send-to-pad "free"))) ;; hyper-b is easier to press
(bind "Super+Shift+n" (lambda () (send-to-pad "free"))) ;; hyper-b is easier to press

(defparameter *services*
  '("noctalia"
    "vicinae server"
    "1password --silent"
    "signal-desktop"))

;; Start orrery and its services only if orrery isn't running yet.
(unless orrery:*wm*
  (orrery:start :display "wayland-1")   ; the name `just nested` printed
  (mapc #'orrery:spawn *services*))

;;;; slynk, when run as the session WM (scripts/session.lisp → orrery:main).
;;;; Loaded from SLY instead, slynk is already here and this does nothing.
;;;; $XDG_DATA_HOME/sly links to the SLY your Emacs loads (Home Manager,
;;;; flakes features/editor/emacs.nix), so this slynk matches it across updates.
(unless (find-package "SLYNK")
  (asdf:load-asd (uiop:xdg-data-home "sly/slynk/slynk.asd"))
  (asdf:load-system "slynk")
  (uiop:symbol-call '#:slynk '#:create-server :port 4008 :dont-close t))
