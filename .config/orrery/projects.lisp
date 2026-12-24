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

(defun shell-quote (string) (uiop:escape-shell-token string))

(defun notify (text)
  "Show TEXT in a notification from orrery."
  (spawn (format nil "noctalia msg notification-show orrery ~A" (shell-quote text))))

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

(defun go-to-tagged-window (key value command app-id)
  "Focus the window whose attribute KEY is VALUE, or run COMMAND and tag the window
it opens so. APP-ID is that window's: no other new window waits to be recognised."
  (let ((window (first (windows-with-attribute key value))))
    (if window
        (focus-window window)
        (spawn command :attributes (list (cons key value)) :app-id app-id))))

(defcommand open-emacs-window ()
  "Open an Emacs frame, visiting the current project's working directory in Dired."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "emacsclient -nc -- ~A" (uiop:escape-shell-token (concatenate 'string (string-right-trim "/" directory) "/")))
               "emacsclient -nc"))))

;; Like RAISE-OR-RUN, but restrict the candidates to the current context.
;; HELD-WINDOWS includes the embedded contexts it presents; CELL-WINDOWS
;; includes its own hidden floats. Both are readers from the WM layer.
;; Gaps: APP-WINDOWS and FOCUSED-WINDOW are internal command-layer readers.
(defun context-emacs-windows ()
  "The Emacs frames of the current context."
  (let* ((cell (presented-cell))
         (local (append (orrery.wm:cell-windows cell)
                        (orrery.wm:held-windows *wm* cell))))
    (remove-if-not (lambda (window) (member window local :test #'eq))
                   (orrery.commands::app-windows *wm* "emacs" :skip))))

(defcommand visit-emacs-window ()
  "Focus or cycle Emacs frames in the current context, or open one at its project root."
  (let ((windows (context-emacs-windows)))
    (if windows
        (focus-window (orrery.model:cycle-after windows (orrery.commands::focused-window)))
        (open-emacs-window))))

(defun emacs-frame-running (form directory)
  "The command that opens an Emacs frame and evaluates FORM, Emacs Lisp text, there
in DIRECTORY. The daemon makes the frame, so only its activation token can tell
orrery which spawn it came from. Emacs sends that only when it raises a visible
frame, which --eval does not do by itself: wait for the frame to show, and raise
it before FORM, which may wait at a prompt."
  (format nil "emacsclient -nc --eval ~A"
          (shell-quote
           (format nil "(run-at-time 0 nil (lambda (frame) ~
                         (with-timeout (0.3) (while (not (frame-visible-p frame)) (sleep-for 0.01))) ~
                         (select-frame-set-input-focus frame) ~
                         (let ((default-directory ~S)) ~A)) ~
                         (selected-frame))"
                   (concatenate 'string (string-right-trim "/" (or directory "~")) "/")
                   form))))

(defcommand open-emacs-journal ()
  "Open today's personal journal in a new Emacs frame in the current context."
  (spawn (emacs-frame-running "(my/journal-note)" nil) :app-id "emacs"))

(defun go-to-emacs-frame (role form)
  "Focus the current project's Emacs frame for ROLE, or open one that evaluates FORM.
Its tag is the attribute \"emacs\": ROLE, then the project's ID if there is one."
  (go-to-tagged-window "emacs" (format nil "~A~@[ ~A~]" role (current-project-id))
                       (emacs-frame-running form (current-working-directory)) "emacs"))

(defparameter *emacs-dired-helper*
  (namestring (merge-pathnames "bin/orrery-dired.el" *load-truename*)))

(defcommand visit-emacs-dired ()
  "Go to the project's Dired frame, or open one."
  (let* ((role (format nil "dired~@[ ~A~]" (current-project-id)))
         (window (find-if (lambda (window)
                            (assoc "emacs-frame" (orrery.wm:window-attributes window)
                                   :test #'string=))
                          (windows-with-attribute "emacs" role))))
    (if window
        (focus-window window)
        (let* ((id (orrery.model:nanoid :size 20))
               (form (format nil "(progn (unless (featurep 'orrery-dired) (load ~S nil t)) (orrery-dired-open ~S))"
                             *emacs-dired-helper* id)))
          (spawn (emacs-frame-running form (current-working-directory))
                 :attributes (list (cons "emacs" role) (cons "emacs-frame" id))
                 :app-id "emacs")))))

(defcommand visit-emacs-find-file ()
  "Go to the project's find-file frame, or open one and pick a file."
  (go-to-emacs-frame "find-file" "(project-find-file)"))

(defcommand visit-emacs-ripgrep ()
  "Start a fresh Consult ripgrep search at the current project's root."
  (let ((root (current-working-directory)))
    (if root
        (spawn (emacs-frame-running
                "(condition-case nil
                     (consult-ripgrep default-directory)
                   (quit (when (frame-live-p frame) (delete-frame frame t))))"
                root)
               :app-id "emacs")
        (notify "No project root for this context"))))

(defcommand open-project-files ()
  "Open Strata in the current project's working directory."
  (let ((directory (current-working-directory)))
    (spawn (if directory
               (format nil "strata ~A" (uiop:escape-shell-token directory))
               "strata"))))

;;;; Pickers on noctalia's orrery/picker panel, its rows kind: a source script
;;;; prints the rows as JSON, the panel filters them, and the chosen row's id goes
;;;; to an orrery command, after the id of an action picked from an action query.
;;;; Both pickers here (find a file, go to a zmx session) share OPEN-PICKER; the
;;;; scripts they list from are in bin/, next to this file.

(defparameter *config-bin*
  (uiop:native-namestring
   (merge-pathnames "bin/" (uiop:pathname-directory-pathname (truename *load-pathname*))))
  "Where the picker source scripts live, as an absolute native path: the argv
goes to exec, so no ~ and no type borrowed from this file's .lisp.")

(defun config-script (name) (concatenate 'string *config-bin* name))

(defun open-picker (prompt source &key flags actions action refresh paged preview)
  "Open the rows picker. SOURCE, ACTIONS and ACTION are argument lists; ACTIONS
lists the actions of a chosen row; FLAGS are (KEY ARG LABEL [ON]) toggles, each
adding ARG to SOURCE while on, and on at open when ON. PAGED supplies a
private output directory after the flags for a source that writes pages.
PREVIEW is a command receiving the selected row's id; use the wide panel."
  (flet ((argv (list) (coerce list 'vector)))
    (spawn (format nil "noctalia msg panel-open orrery/picker:~A ~A"
                   (if preview "pick-preview" "pick")
                   (shell-quote
                    (com.inuoe.jzon:stringify
                     (apply #'project-json-object
                            "kind" "rows" "prompt" prompt
                            "source" (argv source) "action" (argv action)
                            (append
                             (and actions (list "actions" (argv actions)))
                             (and preview (list "preview" (argv preview)))
                             (and flags
                                  (list "flags"
                                        (map 'vector (lambda (flag)
                                                       (project-json-object "key" (first flag) "arg" (second flag)
                                                                            "label" (third flag)
                                                                            "on" (and (fourth flag) t)))
                                             flags)))
                             (and refresh (list "refresh" refresh))
                             (and paged (list "paged" t))))))))))

;;;; Find a file in the current project, then pick something to do with it.
;;;; bin/project-files lists the files (ctrl+h adds hidden ones); the action
;;;; picker is the FILE-ACTIONS query; ACT-ON-FILE runs the choice, with the root
;;;; the picker was opened at. Paths stay strings: a file name with * or [ is no
;;;; pathname to trust.

(defun file-directory (file) (subseq file 0 (or (position #\/ file :from-end t) 0)))

(defun project-relative (file root)
  "FILE relative to ROOT, or FILE when it lies outside it."
  (let ((prefix (concatenate 'string (string-right-trim "/" root) "/")))
    (if (eql 0 (search prefix file)) (subseq file (length prefix)) file)))

(defun emacs-visit (file)
  "Visit FILE in an Emacs frame of the current context, focused first so Emacs
selects it, or in a new frame when the context has none. Acts; returns NIL."
  (let ((windows (context-emacs-windows)))
    (when windows (focus-window (first windows)))
    (spawn (format nil "emacsclient -n~:[c~;~] -- ~A" windows (shell-quote file)))
    nil))

(defun terminal-prefilled (directory command)
  "A ghostty in DIRECTORY with COMMAND typed at its prompt, not run: ghostty's
input option, whose raw: text takes Zig string escapes, so backslashes double."
  (format nil "ghostty --working-directory=~A ~A" (shell-quote directory)
          (shell-quote (format nil "--input=raw:~A"
                               (with-output-to-string (out)
                                 (loop for c across command
                                       do (when (char= c #\\) (write-char c out))
                                          (write-char c out)))))))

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

;;;; Pick a zmx session, of the current project or all of them, and act on it: go
;;;; to it (the window tagged with it, else a new terminal attached to it), attach
;;;; in a new terminal, or kill it. bin/zmx-rows lists the sessions, refreshed
;;;; every 2 s. A prototype of orrery IMP-211. bin/zmx-preview shows the most
;;;; recently focused capturable terminal or the session's scrollback. Terminals
;;;; opened through the picker are tagged "zmx". Older Ghostty windows can
;;;; identify a session by the exact name in zmux's "NAME | ..." title.
;;;; A ▣ beside a session means Orrery has an open window for it.

(defun zmx-window-sessions (window)
  "Names of the zmx sessions WINDOW identifies by attribute or Ghostty title."
  (let ((tag (cdr (assoc "zmx" (orrery.wm:window-attributes window) :test #'string=))))
    (cond ((stringp tag) (list tag))
          (tag tag)
          ((equal (window-app-id window) "com.mitchellh.ghostty")
           (let ((title (window-title window)))
             (when title
               (list (subseq title 0 (search " | " title)))))))))

(defquery zmx-open-windows ()
  "Session names for open Orrery windows, one per association."
  (:fields (id :string))
  (:line id)
  (loop for window in (orrery.wm:attachable-windows *wm*)
        append (loop for name in (zmx-window-sessions window)
                     collect (list :id name))))

(defun zmx-preview-window (name)
  "The capturable terminal for NAME most recently focused by the querying seat."
  (let ((windows (remove-if-not
                  (lambda (window)
                    (and (orrery.wm:window-identifier window)
                         (member name (zmx-window-sessions window) :test #'string=)))
                  (orrery.wm:attachable-windows *wm*))))
    (or (loop for occurrence in (orrery.wm:seat-history (orrery.wm:current-seat))
              for window = (orrery.model:occurrence-window occurrence)
              when (member window windows :test #'eq) return window)
        (first windows))))

(defquery zmx-preview-target ((name string))
  "Capture details for NAME's most recently focused terminal."
  (:fields (identifier :string) (width :integer) (height :integer))
  (:line identifier width height)
  (let ((window (zmx-preview-window name)))
    (when window
      (multiple-value-bind (width height) (orrery.wm:window-size window)
        (list (list :identifier (orrery.wm:window-identifier window)
                    :width width :height height))))))

(defcommand pick-zmx-session ()
  "Pick a zmx session of the current project (ctrl+o: all), or of all when the
context has none, then act on it (GO-TO-ZMX-SESSION)."
  (let ((project (current-project-id)))
    (call-in-wm #'leave-keymap)
    (open-picker (if project (format nil "zmx: ~A" project) "zmx")
                 (append (list (config-script "zmx-rows")) (and project (list "--project" project)))
                 :flags (and project '(("ctrl+o" "all" "all")))
                 :actions '("orrery" "--json" "zmx-actions")
                 :action '("orrery" "go-to-zmx-session")
                 :preview (list (config-script "zmx-preview"))
                 :refresh 2)))

(defquery zmx-actions ((name string))
  "The actions on the zmx session NAME, the default first."
  (:fields (id :string) (title :string))
  (:line id title)
  (declare (ignore name))
  (list (list :id "go" :title "Go to its window, else attach")
        (list :id "attach" :title "Attach in a new terminal")
        (list :id "kill" :title "Kill")))

(defun zmx-attach (name)
  (format nil "ghostty -e env -u ZMX_SESSION ZMX_SESSION_PREFIX= zmx attach ~A" (shell-quote name)))

(defcommand go-to-zmx-session ((name string) (action string))
  "Do ACTION (go, attach or kill) to the zmx session NAME."
  (let ((terminal "com.mitchellh.ghostty"))
    (cond ((string= action "go") (go-to-tagged-window "zmx" name (zmx-attach name) terminal))
          ((string= action "attach")
           (spawn (zmx-attach name) :attributes (list (cons "zmx" name)) :app-id terminal))
          ((string= action "kill") (spawn (format nil "zmx kill ~A" (shell-quote name))))
          (t (refuse "No zmx action ~S." action)))))

(defcommand edit-projects ()
  "Open the project declarations, *PROJECT-REGISTRY-FILE*, in Emacs. Reload
them with RELOAD-PROJECT-REGISTRY (Super+a r)."
  (call-in-wm #'leave-keymap)
  (emacs-visit (namestring *project-registry-file*)))
