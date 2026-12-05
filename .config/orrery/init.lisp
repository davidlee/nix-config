;;;; SLY:  (load "~/.config/orrery/init.lisp")

;; shutup with redefinition warnings
(handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
  (asdf:load-system "orrery"))


(in-package #:orrery) ; eval in context
;; keymap
(bind "Super+space" (lambda () (spawn "vicinae toggle")))
(bind "Super+Return" (lambda () (spawn "kitty")))  ; replaces the foot binding

;;;; RESIZE-MODE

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
;;;; The path is the SLY your Emacs loads (M-: (locate-library "sly")); it is
;;;; a store path, so it goes stale when Emacs's packages update.
(unless (find-package "SLYNK")
  (asdf:load-asd #p"/nix/store/w4fqj04qcyryxzqgwqcpa0z35kqxay6f-emacs-packages-deps/share/emacs/site-lisp/elpa/sly-20261028.112/slynk/slynk.asd")
  (asdf:load-system "slynk")
  (uiop:symbol-call '#:slynk '#:create-server :port 4008 :dont-close t))
