(in-package #:orrery-user)

;;;; The prototype of the project commands. Only a core that does not ship the
;;;; project mode loads this file, which loads project-registry.lisp; on one that does,
;;;; project-settings.lisp takes its place. init.lisp chooses (SHIPPED-PROJECT-MODE-P).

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

(defcommand reload-project-registry ()
  "Reload the project declarations and report how many projects are active."
  (call-in-wm
   (lambda ()
     (reload-projects)
     (notify (format nil "Reloaded ~D active project~:P" (length (active-projects)))))))

(defcommand inspect-project ()
  "Show the current context's project in a notification."
  (let* ((id (current-project-id)) (project (find-project id)))
    (notify (cond (project (format nil "~A (~A)~@[ — ~A~]" (project-name project) id (project-root project)))
                  (id (format nil "Unknown project: ~A" id))
                  (t "No project associated")))))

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

(defcommand setup-project-context (&optional (id string nil))
  "Pick an active project, create or reuse a context named for it, associate it and switch to it."
  (if id
      (call-in-wm
       (lambda ()
         (let ((project (require-active-project id)))
           (when project
             (let* ((name (project-name project))
                    (existing (find-context *wm* name))
                    (problem (project-problem existing id)))
               (cond ((zerop (length name))
                      (refuse "Project ~S needs a non-empty name." id))
                     ((and existing (not (sequence-context-p *wm* existing)))
                      (refuse "~S names an overlay context." name))
                     (problem (refuse "Project ~S for ~S: ~A." id name problem))
                     (t (unless existing
                          (rename-context name (trailing-context *wm*)))
                        (when (set-context-attributes name (project-patch id))
                          (switch-context name)))))))))
      (pick-project "setup-project-context")))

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

(defcommand open-project-files ()
  "Open Strata in the current project's working directory."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "strata ~A" (uiop:escape-shell-token directory))
               "strata"))))

;;;; Find a file in the current project, then pick something to do with it.
;;;; bin/project-files lists the files (ctrl+h adds hidden ones); the action
;;;; picker is the FILE-ACTIONS query; ACT-ON-FILE runs the choice, with the root
;;;; the picker was opened at. Paths stay strings: a file name with * or [ is no
;;;; pathname to trust.

(defun file-directory (file) (subseq file 0 (or (position #\/ file :from-end t) 0)))

(defun project-relative (file root)
  "FILE relative to ROOT, or FILE when it lies outside it."
  (let ((prefix (directory-name root)))
    (if (eql 0 (search prefix file)) (subseq file (length prefix)) file)))

(defun emacs-visit (file)
  "Visit FILE in Emacs, as EMACS-EDITOR does. Acts; returns NIL."
  (spawn (uiop:escape-shell-command (emacs-editor :file file)))
  nil)

(defun terminal-prefilled (directory command)
  "A ghostty in DIRECTORY with COMMAND typed at its prompt, not run."
  (format nil "ghostty --working-directory=~A ~A" (shell-quote directory)
          (shell-quote (ghostty-input command))))

(defun of-file (function)
  "A file action's shell command maker taking the file and the root, from one
taking the file alone."
  (lambda (file root) (declare (ignore root)) (funcall function file)))

(defparameter *file-actions*
  (list (list "Open in Emacs" (of-file #'emacs-visit))
        (list "Open in new Emacs frame" (of-file (lambda (f) (format nil "emacsclient -nc -- ~A" (shell-quote f)))))
        (list "Open with default app" (of-file (lambda (f) (format nil "xdg-open ~A" (shell-quote f))))
              '("png" "jpg" "jpeg" "gif" "webp" "svg" "pdf" "mp4" "mkv" "webm" "mp3" "flac"))
        (list "Copy absolute path" (of-file (lambda (f) (format nil "wl-copy -- ~A" (shell-quote f)))))
        (list "Copy relative path"
              (lambda (f root) (format nil "wl-copy -- ~A" (shell-quote (project-relative f root)))))
        (list "leaf in a terminal at the root"
              (lambda (f root) (terminal-prefilled root (format nil "leaf ~A" (shell-quote (project-relative f root))))))
        (list "Terminal in its directory"
              (of-file (lambda (f) (format nil "ghostty --working-directory=~A" (shell-quote (file-directory f))))))
        (list "Show in Strata" (of-file (lambda (f) (format nil "strata ~A" (shell-quote (file-directory f)))))))
  "What ACT-ON-FILE offers: (LABEL FUNCTION [EXTENSIONS]), FUNCTION making the
shell command from the absolute file and the root (or acting itself and
returning NIL, as EMACS-VISIT does). An action leads the menu for
files of its EXTENSIONS; otherwise the order is this one.")

(defun file-extension (file)
  (let ((dot (position #\. file :start (1+ (or (position #\/ file :from-end t) -1)) :from-end t)))
    (and dot (string-downcase (subseq file (1+ dot))))))

(defquery file-actions ((file string))
  "The actions on FILE, the default first: those leading for its extension, then the rest."
  (:fields (id :string) (title :string))
  (:line id title)
  (let ((extension (file-extension file)))
    (loop for action in (stable-sort (copy-list *file-actions*) #'>
                                     :key (lambda (action) (if (member extension (third action) :test #'equal) 1 0)))
          collect (list :id (first action) :title (first action)))))

(defcommand act-on-file ((root string) (file string) (action string))
  "Run the file action ACTION on FILE, the project root being ROOT."
  (let ((entry (assoc action *file-actions* :test #'string=)))
    (if entry
        (let ((command (funcall (second entry) file root)))
          (when command (spawn command)))
        (refuse "No file action ~S." action))))

(defun hidden-files-last-on-p ()
  "Whether hidden files were on when the file picker last listed (bin/project-files
records it)."
  (probe-file (merge-pathnames "orrery/project-files-hidden"
                               (or (uiop:getenv-absolute-directory "XDG_STATE_HOME")
                                   (merge-pathnames ".local/state/" (user-homedir-pathname))))))

(defcommand find-project-file ()
  "Pick a file of the current project, then what to do with it (ACT-ON-FILE)."
  (let ((root (current-working-directory)))
    (call-in-wm #'leave-keymap)
    (if root
        (open-picker (project-name (current-project)) (list (config-script "project-files") root)
                     :paged t
                     :flags `(("ctrl+h" "hidden" "hidden" ,(hidden-files-last-on-p)))
                     :actions '("orrery" "--json" "file-actions")
                     :action (list "orrery" "act-on-file" root))
        (notify "No project root for this context"))))

(defcommand edit-projects ()
  "Open the project declarations, *PROJECT-REGISTRY-FILE*, in Emacs. Reload
them with RELOAD-PROJECT-REGISTRY (Super+a r)."
  (call-in-wm #'leave-keymap)
  (emacs-visit (namestring *project-registry-file*)))
