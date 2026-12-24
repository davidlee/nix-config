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

;;;; Visit a project from one list, in place of the two pickers of orrery's
;;;; VISIT-PROJECT (a prototype for orrery SL-053): each project's contexts, the most
;;;; recent first and the current one last, then the projects that have none. Enter
;;;; goes there, making the context if need be. Tab also offers a new context.

(defun place-id (project &optional context)
  "The row ID of a place: the CONTEXT ID, if any, a space, and the PROJECT ID.
Context IDs hold no space."
  (format nil "~@[~A~] ~A" context project))

(defun call-with-place (place function)
  "Call FUNCTION with the project ID of PLACE, a row ID, and its context ID or NIL."
  (let ((space (position #\Space place)))
    (if space
        (funcall function (subseq place (1+ space)) (and (plusp space) (subseq place 0 space)))
        (refuse "No project place ~S." place))))

(defun project-places-of (project)
  "The rows of PROJECT, an item of AVAILABLE-PROJECTS: one for each of its contexts, or
one for the project when it has none. Each is a list of its rank and its item."
  (destructuring-bind (&key id name subtitle &allow-other-keys) project
    (or (loop for context in (project-contexts id)
              collect (destructuring-bind (&key ((:id context-id)) ((:name title)) current recency
                                           &allow-other-keys)
                          context
                        (list (if current most-positive-fixnum recency)
                              (list :id (place-id id context-id)
                                    :title title
                                    :subtitle (if (string= title name) subtitle name)
                                    :tag (if current "here" "context")))))
        (list (list nil (list :id (place-id id) :title name :subtitle subtitle
                              :tag "no context yet"))))))

(defquery project-places ()
  "Where PICK-PROJECT-PLACE can go: the contexts of the active projects, then the
active projects without one."
  (:fields (id :string) (title :string) (subtitle :string) (tag :string))
  (:line title tag id)
  (let ((places (mapcan #'project-places-of (available-projects))))
    (mapcar #'second (append (sort (remove nil places :key #'first) #'< :key #'first)
                             (remove nil places :key #'first :test-not #'eq)))))

(defquery project-place-actions ((place string))
  "What can be done at PLACE, the default first."
  (:fields (id :string) (title :string))
  (:line id title)
  (call-with-place place
                   (lambda (project context)
                     (declare (ignore project))
                     (list (list :id "go" :title (if context "Switch to it" "Make its context"))
                           (list :id "new" :title "New context for this project...")))))

(defcommand go-to-project-place ((place string) (action string))
  "Do ACTION at PLACE: go there, or ask for the name of a new context (new)."
  (call-with-place place
                   (lambda (project context)
                     (cond ((string= action "new") (visit-project project))
                           ((string/= action "go") (refuse "No project action ~S." action))
                           (context (visit-project-context project (format nil "@~A" context)))
                           (t (setup-project-context project))))))

(defcommand pick-project-place ()
  "Pick a project's context, or a project to make one for, and switch there."
  (if (available-projects)
      (progn (call-in-wm #'leave-keymap)
             (open-picker "Visit a project" '("orrery" "--json" "project-places")
                          :actions '("orrery" "--json" "project-place-actions")
                          :action '("orrery" "go-to-project-place")))
      (visit-project))) ; which says why there are none
