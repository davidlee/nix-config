;;;; SLY:  (load "~/.config/orrery/init.lisp")

;; shutup with redefinition warnings
;; Only from SLY: as the session WM, orrery is already loaded, and reloading
;; it in a live session can stall river (orrery ISS-003).
(unless (find-package "ORRERY")
  (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
    (asdf:load-system "orrery")))

(load "~/dev/orrery/src/commands/commands.lisp") ;; load default binds

(in-package #:orrery) ; eval in context

(defcommand toggle-share ()
  "The container the selection stands for: side by side, or stacked."
  (let ((*rules* '(share-h share-v)))
    (cycle-rule)))

;; A container already in another rule (master-stack, overlay, tabbed) goes to
;; share-h first, then toggles. Same for the root:
;;   (defcommand toggle-root-share () (let ((*rules* '(share-h share-v))) (cycle-root-rule)))

;; A scrolling strip of third-width columns at the root (orrery SL-020). Width
;; is a param of the strip's root, not a global default; it stays with the
;; root's run-h entry when the root's rule is cycled away and back.
(defcommand strip ()
  "Make the current cell's root a strip of columns a third of the screen wide."
  (set-rule 'run-h :root)
  (edit-tree (current-cell) (lambda (tree) (tree-set-param tree :root :width 1/3))))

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
               "Pick a window in noctalia and attach it to the current context."))

(bind "Ctrl+Alt+Delete" 'open-session-panel)
(bind "Ctrl+Shift+grave" 'toggle-quick-terminal)

(bind "Super+Ctrl+Delete" 'rescue-terminal)
(bind "Super+Return" 'start-ghostty)
(bind "Super+Shift+Return" 'start-firefox)
(bind "Super+space" 'toggle-vicinae)
(bind "Super+Alt+space" 'toggle-launcher)

(bind "Super+Ctrl+comma" 'toggle-settings)
(bind "Super+Home" 'focus-previous)
(bind "Super+End" 'focus-next)
(bind "Super+Shift+u" 'toggle-dnd)
(bind "Super+Ctrl+m" 'reset-mic-volume)
(bind "Super+backslash" 'toggle-audio-sink)
(bind "F9" 'toggle-dictation)
(bind "F10" 'annotate-area)
(bind "Ctrl+F10" 'annotate-screen)

(bind "Ctrl+Alt+Shift+l" 'show-clock)
(bind "Super+l" 'toggle-control-center)
(bind "Super+Shift+j" 'pick-window)
(bind "Super+j" 'pick-context)
(bind "Super+y" 'toggle-wallpaper)
(bind "Super+u" 'toggle-notifications)

(bind "Super+Ctrl+Shift+r" 'stop) ;; restart intact from .worktrees/stable
(bind "Super+t" 'toggle-share)
(bind "Super+Shift+s" 'strip)
(bind "Super+Shift+e" 'exit-session)
(bind "Super+p" 'shape-mode)

(bind "Super+q" 'close-window)
(bind "Super+k" 'start-kitty)
(bind "Super+c" 'toggle-clipboard)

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
             ("Super+e" "io.github.lgse.Strata" "strata"))
      do (let ((app-id app-id) (command command))
           (bind key (lambda () (raise-or-run app-id command)))))

;;;; Introspection, from SLY: (show-tree) for the current context, (show-tree 5)
;;;; for the fifth. Rule, params and weight per container; app id, title and
;;;; id per window; * marks the focused window. Read-only; runs on the WM
;;;; thread through CALL-IN-WM, so it is safe off it.

(defun tree-lines (item &optional (depth 0) (weight 1))
  "Indented lines for ITEM, a container or a window, DEPTH deep."
  (let ((pad (make-string (* 2 depth) :initial-element #\Space))
        (w (if (= weight 1) "" (format nil "  ×~a" weight))))
    (if (orrery.model::container-p item)
        (cons (format nil "~a~(~a~)~@[ ~s~]~a" pad (orrery.model::container-rule item)
                      (orrery.model::rule-params item) w)
              (loop for child in (orrery.model::container-children item)
                    append (tree-lines (orrery.model::child-item child) (1+ depth)
                                       (orrery.model::child-weight child))))
        (list (format nil "~a~:[ ~;*~]~a  ~s  ~a~a" pad
                      (eq item (orrery.commands::focused-window))
                      (window-app-id item) (window-title item) (window-id item) w)))))

(defun show-tree (&optional position)
  "Print the tree of the context at 1-based POSITION, the current one by default."
  (format t "~{~a~%~}"
          (call-in-wm
           (lambda ()
             (let* ((context (if position
                                 (nth (1- position) (context-sequence *wm*))
                                 (current-context)))
                    (cell (context-cell context)))
               (list* (format nil "context ~a  camera ~a  floats ~a"
                              (context-id context)
                              (orrery.model::camera-x (cell-camera cell))
                              (length (cell-floating cell)))
                      (tree-lines (cell-tree cell)))))))
  (values))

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
