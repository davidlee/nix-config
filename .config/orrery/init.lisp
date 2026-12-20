;;;; SLY:  (load "~/.config/orrery/init.lisp")

;; shutup with redefinition warnings
;; Only from SLY: as the session WM, orrery is already loaded, and reloading
;; it in a live session can stall river (orrery ISS-003).
(unless (find-package "ORRERY")
  (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
    (asdf:load-system "orrery")))

;; The config's own package: orrery's exported names, and whatever is defined
;; here. A name orrery does not export is written with its package, so each one
;; shows as a gap (orrery CHR-030).
(defpackage #:orrery-user
  (:use #:cl #:orrery))
(in-package #:orrery-user)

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
 :embed-border '(:width 3 :focused "#83a598" :unfocused "#458588") ; an embed's frame and name bar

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

 :split-width 20
 :split-colour "#8ec07cdd"

 :font-family "ZedMono Nerd Font Mono Extd"
 :font-size 18

 :float-offset '(16 16)       ; where a new float lands, from its predecessor
 :float-margin 32)            ; how much of a clamped float stays on screen

(setf *double-click-interval* 220) ; ms: a double-click on a title (default 300)

;;;; Shell commands, ported from ~/.config/umbriel/keybinds. Their keys are
;;;; in bindings.lisp.

(define-shell-commands
  (start-ghostty "ghostty" "Start a terminal, ghostty.")
  (start-firefox "firefox" "Start a browser, firefox.")
  (toggle-vicinae "vicinae toggle" "Show vicinae's launcher, or hide it.")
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
                (member (orrery.wm:window-app-id window) app-ids :test #'string-equal)))))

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

;;;; Key bindings: those that differ from orrery's own. After the commands above,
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
