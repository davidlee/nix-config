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

 :pinned `(:bar-focused ("#af3a03" "#ffffff")  ; a pinned window's bars: dark
                        :bar-active ("#5c2c10" "#b8a090")   ;   orange, and a pin before
                        :bar-inactive ("#3a2010" "#999988") ;   each title (nf-oct-pin)
                        :title-badge ,(format nil "~C " (code-char #xF435)))
 ;; ^ changes laid over this style for the pinned context alone: any setting
 ;;   but :inner-gap, :nested-gap and :title-bars, which a context sets itself.

 :pinned `(:bar-focused ("#af3a03" "#ffffff")  ; a pinned window's bars: dark
                        :bar-active ("#5c2c10" "#b8a090")   ;   orange, and a pin before
                        :bar-inactive ("#3a2010" "#999988") ;   each title (nf-oct-pin)
                        :title-badge ,(format nil "~C " (code-char #xF435)))
 ;; ^ changes laid over this style for the pinned context alone: any setting
 ;;   but :inner-gap, :nested-gap and :title-bars, which a context sets itself.

 :layout-icons orrery:*layout-icons*
 ;; ^ the icon at the right end of every bar and tab, naming the innermost
 ;;   container's layout: a container's own, else the window's container's.
 ;;   A plist of rule and icon: drawn, (:grid 16 (:rect x y w h) ...), or a
 ;;   string, a font glyph. A rule left out shows none; leave the setting
 ;;   out for no icons. Mix: (list* 'tabbed "T" orrery:*layout-icons*)
 :icon-size 16                ; the icon's cell; a multiple of 16 draws sharpest

 :bar-border "#555544"        ; the 1px line inside a bar, and the focused
                                        ;   window's inner border
 :selection-width 3
 :selection-colour "#00bbff"

 :split-width 20
 :split-colour "#8ec07cdd"

 :font-family "Iosevka Nerd Font Mono"
 :font-size 18

 :float-offset '(16 16)       ; where a new float lands, from its predecessor
 :float-margin 32             ; how much of a clamped float stays on screen

 :strip-centre :on-overflow   ; a strip's focused column: :never, :always, or when
                                        ;   it and the column focus came from don't fit
 :strip-centre-fitting t)     ; centre a strip narrower than the screen

(setf *double-click-interval* 220) ; ms: a double-click on a title (default 300)


;; Projects: orrery's own where the running core ships them, else the prototype's.
;; Whole files are chosen: this package inherits what orrery exports, so an old
;; definition would replace the shipped one of its name.
(defun shipped-project-mode-p ()
  "Whether the running core ships the project mode: orrery exports PROJECT-MODE."
  (eq :external (nth-value 1 (find-symbol "PROJECT-MODE" (find-package "ORRERY")))))

;; One compilation unit: each file calls functions the other defines.
(with-compilation-unit ()
  (load (merge-pathnames "integrations.lisp" *load-pathname*))
  (load (merge-pathnames (if (shipped-project-mode-p) "project-settings.lisp" "projects.lisp")
                         *load-pathname*)))
(load (merge-pathnames "desktop.lisp" *load-pathname*))

;;;; Shell commands, ported from ~/.config/umbriel/keybinds. Their keys are
;;;; in bindings.lisp.

(define-shell-commands
 (start-firefox "firefox" "Start a browser, firefox.")
 (toggle-vicinae "vicinae toggle" "Show vicinae's launcher, or hide it.")
 (toggle-audio-sink "~/.config/umbriel/scripts/toggle-audio-sink"
                    "Switch the default sink between speakers and headphones.")
 (toggle-dictation "~/.local/bin/dictate toggle" "Start or stop streaming dictation.")
 (annotate-area "~/.config/umbriel/scripts/screenshot area"
                "Capture a region and annotate it in satty.")
 (annotate-screen "~/.config/umbriel/scripts/screenshot screen"
                  "Capture the screen and annotate it in satty.")
 (toggle-timeblocks "noctalia msg panel-toggle davidlee/timeblocks:schedule"
                    "Show or hide today's timeblocks.")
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
;; APP-ID, a string or a list of them, matches ignoring case.
(define-pad "music" :app-id "spotify" :command "spotify"
            :box '(1/8 1/8 3/4 3/4))
(define-pad "passwords" :app-id '("1password" "com.onepassword.OnePassword")
            :command "1password" :box '(1/4 1/6 1/2 2/3))
(define-pad "signal" :app-id "signal" :command "signal-desktop"
            :box '(2/8 2/8 3/5 3/5))
(define-pad "email" :app-id "com-fastmail-fastmail" :command "fastmail"
            :box '(2/8 2/8 3/5 3/5))
(define-pad "discord" :app-id "discord" :command "discord"
            :box '(2/8 2/8 3/5 3/5))
(define-pad "notes" :app-id "com.system76.CosmicEdit" :command "cosmic-edit"
            :box '(2/8 2/8 3/5 3/5))
(define-pad "clock" :app-id "clock.clock.clock" :command "~/.local/bin/clock"
            :box '(1/5 1/5 1/5 1/5))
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

;;;; slynk: orrery starts it before anything else when ORRERY_SLYNK_PORT is set,
;;;; as river's init sets it (~/.config/river/init), so Emacs can attach even if
;;;; this file hangs. Not started here: a fixed port would clash with the live
;;;; session's under promotion's config check (orrery IMP-179).
