(in-package #:orrery-user)

(load (merge-pathnames "project-registry.lisp" *load-pathname*))
(reload-projects)

;;;; A context's project is the string value of its "project" attribute, a key
;;;; only this file interprets; its other attributes are left alone. Attributes
;;;; belong to the context: an association follows it through renames and
;;;; reordering, survives config reloads and an Orrery restart, and keeps the
;;;; context from automatic collection; closing it removes both. A value that is
;;;; not a string, an unknown ID, and a root that does not exist all fall back to
;;;; the launchers' defaults. Nothing is associated at load or restore; only the
;;;; commands below write. Context names, not @ids: the facade does not export
;;;; the context parameter type (orrery ISS-070).
(defun project-patch (id)
  "The attribute patch that sets the project to ID, or deletes it when ID is NIL."
  (list (cons "project" id)))

(defun attributes-project-id (attributes)
  "The project ID in the attribute record ATTRIBUTES: its \"project\" value when that is a string."
  (let ((value (cdr (assoc "project" attributes :test #'string=))))
    (and (stringp value) value)))

(defun project-problem (context id)
  "Why CONTEXT, or a context yet to be made when NIL, cannot take project ID (NIL
clears it), else NIL. Changes nothing. On the WM thread."
  (nth-value 1 (checked-merge-attributes (and context (context-attributes context))
                                         (project-patch id))))

(defun current-project-id ()
  (when *wm*
    (call-in-wm (lambda () (attributes-project-id (context-attributes (current-context)))))))

(defun current-project () (find-project (current-project-id)))
(defun current-project-root () (let ((project (current-project))) (when project (project-root project))))

(defun current-working-directory ()
  "The ambient project directory, when it exists; otherwise NIL for the launcher's default."
  (let ((root (current-project-root)))
    (when (and root (uiop:directory-exists-p (uiop:ensure-directory-pathname root))) root)))

(defquery available-projects ()
  "List active projects for selection."
  (:fields (name :string) (root :string) (id :string))
  (:line name root id)
  (loop for project in (active-projects)
        collect (list :name (project-name project) :root (project-root project) :id (project-id project))))

(defun pick-project (command)
  (call-in-wm #'leave-keymap)
  (spawn (format nil "orrery available-projects | noctalia dmenu | cut -f3 | orrery ~A -" command)))

(defun require-active-project (id)
  (let ((project (find-project id)))
    (if (and project (project-active project)) project
        (refuse "No active project ~S." id))))

(defcommand associate-project (&optional (id string nil))
  "Associate this context with an active project, prompting when no ID is supplied."
  (if id
      (when (require-active-project id)
        (call-in-wm (lambda () (set-context-attributes (current-context) (project-patch id)))))
      (pick-project "associate-project")))

(defcommand clear-project ()
  "Clear this context's project association, keeping its other attributes."
  (call-in-wm (lambda () (set-context-attributes (current-context) (project-patch nil)))))

(defquery project-association ()
  "The current context's explicit project association, if any."
  (:fields (id :string) (name :string) (root :string))
  (:line id name root)
  (let* ((id (current-project-id)) (project (find-project id)))
    (when id (list (list :id id :name (and project (project-name project))
                         :root (and project (project-root project)))))))

(defcommand inspect-project ()
  "Show the current context's project in a notification."
  (let* ((id (current-project-id)) (project (find-project id)))
    (spawn (format nil "noctalia msg notification-show orrery ~A"
                   (uiop:escape-shell-token
                    (cond (project (format nil "~A (~A)~@[ — ~A~]" (project-name project) id (project-root project)))
                          (id (format nil "Unknown project: ~A" id))
                          (t "No project associated")))))))

(defquery project-contexts ((id string))
  "Contexts explicitly associated with project ID."
  (:fields (name :string) (id :id))
  (:line name id)
  (loop for item in (contexts)
        when (equal id (attributes-project-id (getf item :attributes)))
          collect (list :name (or (getf item :name) "Unnamed context") :id (getf item :id))))

(defcommand create-project-context ((id string) (name string))
  "Create a named context and associate it with an active project."
  (when (and (require-active-project id)
             (or (plusp (length name)) (refuse "A new context needs a name.")))
    (call-in-wm
     (lambda ()
       (let ((problem (project-problem nil id)))
         (cond ((find-context *wm* name) (refuse "A context already has the name ~S." name))
               (problem (refuse "Project ~S: ~A." id problem))
               (t (switch-context name)
                  (set-context-attributes name (project-patch id)))))))))

(defvar *project-context-setup* nil
  "Pairs of (CONTEXT-NAME PROJECT-ID), with NIL for an unassociated context.")

(defun setup-pair-ready-p (name id)
  "True when the setup pair NAME, ID can be applied; else refuse and return NIL.
Changes nothing. A context that exists is checked against its own attributes, a
new one against none. On the WM thread."
  (let ((existing (and (stringp name) (find-context *wm* name))))
    (and (or (and (stringp name) (plusp (length name)))
             (refuse "Invalid project context name: ~S." name))
         (or (null id) (require-active-project id))
         (or (null existing) (sequence-context-p *wm* existing)
             (refuse "~S names an overlay context." name))
         (let ((problem (project-problem existing id)))
           (or (null problem) (refuse "Project ~S for ~S: ~A." id name problem))))))

(defcommand setup-project-contexts ()
  "Create missing configured project contexts and apply their associations.
Every pair is checked before anything changes, so one that fails refuses them
all. A rerun keeps the contexts and their other attributes, setting only the project."
  (call-in-wm
   (lambda ()
     ;; Checks and writes share this one WM call: nothing interleaves.
     (let ((pairs *project-context-setup*))
       (when (and (or (= (length pairs) (length (remove-duplicates pairs :key #'first :test #'equal)))
                      (refuse "Project context setup has duplicate context names."))
                  (loop for (name id) in pairs always (setup-pair-ready-p name id)))
         (loop for (name id) in pairs
               do (unless (find-context *wm* name)
                    (rename-context name (trailing-context *wm*)))
                  (set-context-attributes name (project-patch id))))))))

(defcommand visit-project (&optional (id string nil))
  "Choose an active project, then choose one of its contexts or name a new context."
  (cond ((null id) (pick-project "visit-project"))
        ((require-active-project id)
         (let ((contexts (call-in-wm (lambda () (project-contexts id))))
               (argument (uiop:escape-shell-token id)))
           (call-in-wm #'leave-keymap)
           (spawn (if contexts
                      (format nil "orrery project-contexts ~A | noctalia dmenu | orrery switch-context -" argument)
                      (format nil "noctalia dmenu -p 'Name new project context' </dev/null | orrery create-project-context ~A -" argument)))))))

(defcommand start-ghostty ()
  "Start a terminal in the current project's working directory."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "ghostty --working-directory=~A" (uiop:escape-shell-token directory))
               "ghostty"))))

(defcommand open-emacs-window ()
  "Open an Emacs frame, visiting the current project's working directory in Dired."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "emacsclient -nc -- ~A" (uiop:escape-shell-token (concatenate 'string (string-right-trim "/" directory) "/")))
               "emacsclient -nc"))))

(defcommand open-project-files ()
  "Open Strata in the current project's working directory."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "strata ~A" (uiop:escape-shell-token directory))
               "strata"))))
