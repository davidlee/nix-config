(in-package #:orrery-user)

(load (merge-pathnames "project-registry.lisp" *load-pathname*))
(reload-projects)

;;;; Context association is personal config state. No context metadata extension
;;;; exists yet; the weak keys follow live contexts through renames and reordering.
;;;; Associations survive config reload, but a collected context or WM restart
;;;; loses them. The context readers below are exported by the WM layer (facade gap).
(defvar *context-projects* (make-hash-table :test #'eq :weakness :key))

(defun current-project-id ()
  (when *wm*
    (call-in-wm (lambda () (gethash (current-context) *context-projects*)))))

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
        (call-in-wm (lambda () (setf (gethash (current-context) *context-projects*) id))))
      (pick-project "associate-project")))

(defcommand clear-project ()
  "Clear this context's project association."
  (call-in-wm (lambda () (remhash (current-context) *context-projects*))))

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
  (loop for context in (orrery.wm:context-sequence *wm*)
        when (equal id (gethash context *context-projects*))
          collect (list :name (or (orrery.wm:context-name context) "Unnamed context")
                        :id (orrery.wm:context-id context))))

(defcommand create-project-context ((id string) (name string))
  "Create a named context and associate it with an active project."
  (when (and (require-active-project id)
             (or (plusp (length name)) (refuse "A new context needs a name.")))
    (call-in-wm
     (lambda ()
       (if (find-context *wm* name)
           (refuse "A context already has the name ~S." name)
           (progn (switch-context name) (associate-project id)))))))

(defvar *project-context-setup* nil
  "Pairs of (CONTEXT-NAME PROJECT-ID), with NIL for an unassociated context.")

(defcommand setup-project-contexts ()
  "Create missing configured project contexts and apply their associations."
  (call-in-wm
   (lambda ()
     ;; The sequence membership and trailing-context readers are WM-layer APIs
     ;; (facade gaps). Reuse the ordinary naming command for creation.
     (let ((pairs *project-context-setup*))
       (when (and (or (= (length pairs) (length (remove-duplicates pairs :key #'first :test #'equal)))
                      (refuse "Project context setup has duplicate context names."))
                  (loop for (name id) in pairs
                        always (and (or (and (stringp name) (plusp (length name)))
                                        (refuse "Invalid project context name: ~S." name))
                                    (or (null id) (require-active-project id))
                                    (let ((existing (find-context *wm* name)))
                                      (or (null existing)
                                          (orrery.wm:sequence-context-p *wm* existing)
                                          (refuse "~S names an overlay context." name))))))
         (loop for (name id) in pairs
               for context = (or (find-context *wm* name)
                                 (let ((blank (orrery.wm:trailing-context *wm*)))
                                   (rename-context name blank)
                                   blank))
               do (if id
                      (setf (gethash context *context-projects*) id)
                      (remhash context *context-projects*))))))))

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
