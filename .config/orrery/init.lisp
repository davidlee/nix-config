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

 :bar-border "#555544"        ; the 1px line inside a bar, and the focused
                                        ;   window's inner border
 :selection-width 3
 :selection-colour "#00bbff"

 :font-family "ZedMono Nerd Font Mono Extd"
 :font-size 18

 :float-offset '(16 16)       ; where a new float lands, from its predecessor
 :float-margin 32)            ; how much of a clamped float stays on screen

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

;; Pickers in a noctalia plugin panel (orrery IMP-139), a prototype. The plugin
;; is ./noctalia/picker, added to noctalia as a path source. It runs SOURCE,
;; shows its items as KIND ("window", "context" or "tree") says, and runs
;; ACTION with the chosen item's @id appended: the same list | pick | act as
;; above, with icons, contexts and fuzzy search. The tree comes indented, its
;; containers expand and collapse, and no `@id` is cut out of a line. DELETE,
;; when given, runs on Delete the way ACTION runs on Enter, and the panel stays
;; open. ~S writes a string as JSON does, for the plain strings here; none may
;; hold a ', which ends the shell quote.
(defun panel-picker (kind prompt source action &optional delete)
  "The shell line that opens orrery's noctalia picker over SOURCE, for ACTION,
and DELETE when given."
  (format nil "noctalia msg panel-open orrery/picker:pick '{\"kind\":~S,\"prompt\":~S,\"source\":[~{~S~^,~}],\"action\":[~{~S~^,~}]~@[,\"delete\":[~{~S~^,~}]~]}'"
          kind prompt source action delete))

;; CONTEXTS with each context's recency, so the picker can sort by use as well
;; as by sequence (Tab toggles). Two reaches into internals, WM-CONTEXTS (most
;; recently used first) and CONTEXT-ITEM: a promotion candidate, the field on
;; CONTEXTS itself.
(defquery contexts-with-recency ()
  "Every context as CONTEXTS serves it, plus its recency: 1 for the current
context, 2 for the one used before it, and so on."
  (:fields (id :id) (position :integer) (name :string) (current :boolean)
           (windows :ids) (recency :integer))
  (:line name position id)
  (let ((recent (orrery.wm::wm-contexts *wm*)))
    (loop for context in (context-sequence *wm*)
          for position from 1
          collect (append (orrery.commands::context-item context position)
                          (list :recency (1+ (position context recent)))))))

;; Attach, then focus: ATTACH-WINDOW leaves a window the context already holds
;; alone, silently, so picking one used to do nothing. Now it is focused, ready
;; to swap. The picker appends the @id, which sh hands the line as $1.
;; Promotion candidate: ATTACH-WINDOW focusing a window already held.
(defparameter *attach-and-focus*
  '("sh" "-c" "orrery attach-window \"$1\" && orrery focus-window \"$1\"" "sh"))

(define-shell-commands
  (pick-window-panel
   (panel-picker "window" "Attach a window" '("orrery" "--json" "windows") *attach-and-focus*)
   "Pick a window in orrery's noctalia panel, attach it to the current context and
focus it; one the context already holds is just focused.")
  (pick-context-panel
   (panel-picker "context" "Switch context" '("orrery" "--json" "contexts-with-recency")
                 '("orrery" "switch-context"))
   "Pick a context in orrery's noctalia panel and switch to it.")
  (pick-tree-panel
   (panel-picker "tree" "Focus a window" '("orrery" "--json" "tree") '("orrery" "focus-window")
                 '("orrery" "detach-window"))
   "Show the current context's tree in orrery's noctalia panel; pick a window to focus
it, or press Delete to detach it from the context."))


;; stuff the shell provides
(defkeymap (shell-mode)
  ("space" leave-keymap)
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

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; KEY BINDINGS
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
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

(bind "F9" 'toggle-dictation)
(bind "F10" 'annotate-area)
(bind "Ctrl+F10" 'annotate-screen)

(bind "Super+Shift+u" 'toggle-dnd)
(bind "Super+Ctrl+m" 'reset-mic-volume)
(bind "Super+backslash" 'toggle-audio-sink)

(bind "Super+Shift+b" 'toggle-title-bars)
(bind "Super+Ctrl+b" 'toggle-context-title-bars)
(bind "Super+l" 'toggle-control-center)
(bind "Ctrl+Alt+Shift+l" 'show-clock)

(bind "Super+Shift+j" 'pick-window-panel) ; was pick-window, noctalia dmenu
(bind "Super+Shift+t" 'pick-tree-panel) ; was pick-tree, noctalia dmenu
(bind "Super+j" 'pick-context-panel) ; was pick-context, noctalia dmenu
(bind "Super+Ctrl+Shift+r" 'stop) ;; restart intact from .worktrees/stable
(bind "Super+t" 'toggle-share)
(bind "Super+Shift+s" 'strip)
(bind "Super+Shift+g" 'toggle-gaps)
(bind "Super+Shift+e" 'exit-session)
(bind "Super+p" 'shape-mode)
(bind "Super+q" 'close-window)
(bind "Super+Shift+w" 'strip-width-cycle)
(bind "Super+k" 'start-kitty)

(bind "Super+Shift+comma" 'shell-mode)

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
;; order, or start it. Lambdas until orrery IMP-019.
(loop for (key app-id command)
        in '(("Ctrl+Alt+Shift+grave" "emacs" "emacsclient -n -c")
             ("Super+apostrophe" "com.mitchellh.ghostty" "ghostty")
             ("Ctrl+Alt+Shift+b" "firefox-devedition" "firefox")
             ("Super+semicolon" "kitty" "kitty")
             ("Ctrl+Alt+Shift+e" "org.kde.dolphin" "dolphin")
             ("Super+Ctrl+Alt+Shift+e" "dev.noctalia.luciole" "luciole")
             ("Super+e" "io.github.lgse.Strata" "strata")

             ("Ctrl+Alt+Shift+g" "signal" "signal")
             ("Ctrl+Alt+Shift+y" "spotify" "spotify")
             ("Ctrl+Alt+Shift+1" "1password" "com.1password.OnePassword")
             ("Ctrl+Alt+Shift+c" "fastmail" "com-fastmail-fastmail")
                                        ;("Ctrl+Alt+Shift+d" "discord")
                                        ;("Ctrl+Alt+Shift+c" "edit")
             )
      do (let ((app-id app-id) (command command))
           (bind key (lambda () (raise-or-run app-id command)))))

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
