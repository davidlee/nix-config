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

;;;; Shell commands, ported from ~/.config/umbriel/keybinds. Their keys, like
;;;; every key binding, are in bindings.lisp.

(define-shell-commands
  (start-ghostty "ghostty" "Start a terminal, ghostty.")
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
  (toggle-quick-terminal "ghostty +toggle-quick-terminal"
                         "Toggle ghostty's quick terminal.")
  (rescue-terminal "systemd-run --user --scope --slice=session.slice --quiet kitty --class emergency-htop -o initial_window_width=120c -o initial_window_height=40c -e htop"
                   "htop in session.slice, which oom.nix protects from app.slice hogs."))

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

;; Key help for modes (orrery IDE-029), a prototype. While a mode in
;; *KEY-HELP-MODES* is up, the panel of ./noctalia/keys (`orrery-config/keys`)
;; lists its binds: the keys, the command, and the command's first doc line. The
;; panel never takes the keyboard. orrery has no hook on a mode change, so
;; ENTER-MODE and LEAVE-MODE are wrapped (sb-int:encapsulate): a missing
;; extension point.
;; JSON-OBJECT reaches into orrery.model for orrery's JSON writer, as the
;; picker requests could. Each change spawns a `noctalia msg`; two in quick
;; succession may arrive out of order (IMP-008's feed would not).
(defparameter *key-help-modes* '(resize-mode shape-mode selection-mode shell-mode
                                layout-rule-mode root-keys-mode)
  "The modes that show a noctalia panel: their own binds, or for ROOT-KEYS-MODE
every key at root.")

;; DEFKEYMAP takes no docstring, so the modes' docs are set here; the panel
;; shows them under its header.
(setf (documentation 'resize-mode 'variable) "Grow or shrink the selection by its edges."
      (documentation 'shape-mode 'variable) "Reshape the selection's container: rotate, mirror, equalise, unwrap."
      (documentation 'selection-mode 'variable) "Extend the selection over its siblings, then group them under a rule."
      (documentation 'shell-mode 'variable) "One shell toggle, then back to root."
      (documentation 'layout-rule-mode 'variable) "Set the container's layout rule, or group a selected run under it.")

(defvar *key-help-shown* nil
  "The mode the key-help panel shows, or NIL when it is closed.")

(defvar *mode-changing* nil
  "True inside a wrapped mode change, so the change it nests is not shown alone.")

(defun key-help-name (target)
  "TARGET as the panel names it, a call with its arguments; NIL for a function."
  (multiple-value-bind (command arguments) (target-call target)
    (unless (functionp command)
      (format nil "~{~a~^ ~}"
              (mapcar (lambda (part) (if (symbolp part) (string-downcase part) part))
                      (cons command arguments))))))

(defun key-help-summary (command)
  "The first sentence of COMMAND's documentation, on one line, or NIL."
  (let ((doc (and (symbolp command) (documentation command 'function))))
    (when doc
      (let ((line (substitute #\Space #\Newline doc)))
        (subseq line 0 (let ((end (search ". " line))) (and end (1+ end))))))))

(defun key-help-binds (keymap)
  "KEYMAP's binds as JSON objects, one per target in the order first bound,
each with every key bound to it. Binds that differ only in their command's
arguments get no summary: it would be the same for each."
  (let* ((keys (keymap-keys keymap))
         (targets (mapcar (lambda (key) (keymap-lookup keymap key)) keys))
         (binds (remove-duplicates targets :test #'equal :from-end t))
         (commands (mapcar (lambda (target) (values (target-call target))) binds)))
    (loop for bind in binds
          for command in commands
          collect (orrery.model::json-object
                   "keys" (coerce (loop for key in keys
                                        for target in targets
                                        when (equal target bind)
                                          collect (key-string key))
                                  'vector)
                   "command" (key-help-name bind)
                   "summary" (and (= 1 (count command commands))
                                  (key-help-summary command))))))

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

(load (merge-pathnames "root-keys.lisp" *load-pathname*))

(defun key-help-panel (mode)
  "The noctalia panel that shows MODE's help."
  (if (eq mode 'root-keys-mode) "orrery-config/keys:root" "orrery-config/keys:keys"))

(defun noctalia-msg (&rest arguments)
  "Send noctalia the message ARGUMENTS, strings, and wait for nothing."
  (handler-case
      (uiop:launch-program (list* "noctalia" "msg" arguments)
                           :output nil :error-output nil)
    (error (condition) (warn "orrery: noctalia msg: ~A" condition))))

(defun show-key-help (seat)
  "Open, update or close the key-help panel for SEAT's mode, when it changed."
  (let ((mode (find (seat-keymap seat) *key-help-modes*)))
    (unless (eq mode *key-help-shown*)
      (if mode
          (noctalia-msg "panel-open" (key-help-panel mode)
                        (if (eq mode 'root-keys-mode)
                            (help-groups-json '*root-keymap*)
                            (key-help-json mode)))
          (noctalia-msg "panel-close" (key-help-panel *key-help-shown*)))
      (setf *key-help-shown* mode))))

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

;; Super+w (cycle-rule) steps through *RULES*; overlay is reached by Super+o o.
;; Also the rule a new cell's root starts with is the first, unchanged.
(setf *rules* (remove 'overlay *rules*))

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

;;;; Key bindings: every one of them, root and modes. After the commands above,
;;;; since a target that names nothing yet warns.
(load (merge-pathnames "bindings.lisp" *load-pathname*))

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
