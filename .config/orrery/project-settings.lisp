(in-package #:orrery-user)

;;;; Settings for the projects orrery ships (its docs/projects.md). Only a core that
;;;; ships the project mode loads this file; on any other, projects.lisp takes its
;;;; place. init.lisp chooses (SHIPPED-PROJECT-MODE-P). The projects are declared in
;;;; ~/.config/projects/projects.lisp, orrery's default.

(setf *editor* 'emacs-editor
      *file-manager* "strata"
      *terminal* 'ghostty-terminal)

;; bin/orrery-project-files of the checkout this core runs from. Remove this once
;; the host installs the program: orrery then finds it on PATH.
(setf *project-file-source*
      (list (uiop:native-namestring
             (asdf:system-relative-pathname "orrery" "bin/orrery-project-files"))))

;;;; File actions of my own, among orrery's: (ID TITLE FUNCTION [EXTENSIONS]). The
;;;; first is what Enter does.

(defun terminal-prefilled (directory command)
  "Open a ghostty in DIRECTORY with COMMAND typed at its prompt, not run."
  (spawn (append (ghostty-terminal :directory directory) (list (ghostty-input command)))
         :directory directory))

(defun visit-in-new-frame (file root)
  (spawn (list "emacsclient" "-nc" "--" file) :directory root))

(defun leaf-in-terminal (file root)
  (terminal-prefilled root (format nil "leaf ~A"
                                   (shell-quote (orrery.projects:path-below root file)))))

(setf *file-actions*
      (destructuring-bind (edit &rest others) (default-file-actions)
        `(,edit
          ("new-frame" "Open in new Emacs frame" visit-in-new-frame)
          ,@others
          ("leaf" "leaf in a terminal at the root" leaf-in-terminal))))
