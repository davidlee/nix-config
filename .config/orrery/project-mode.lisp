(in-package #:orrery-user)

;;;; The prototype's project mode. Only a core that does not ship its own loads this
;;;; file (bindings.lisp): there, DEFKEYMAP would reset orrery's.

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

(bind-keys *root-keymap*
  "Applications"
  ("Super+Return" start-ghostty))
