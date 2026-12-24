(in-package #:orrery-user)

;;;; My own pickers, Emacs and zmx. The current project comes from orrery's
;;;; CURRENT-PROJECT-ID and CURRENT-WORKING-DIRECTORY.

(defun shell-quote (string) (uiop:escape-shell-token string))

(defun notify (text)
  "Show TEXT in a notification from orrery."
  (spawn (format nil "noctalia msg notification-show orrery ~A" (shell-quote text))))

(defun directory-name (directory)
  "DIRECTORY, a string, with one slash at its end."
  (concatenate 'string (string-right-trim "/" directory) "/"))

;;;; Pickers on noctalia's orrery/picker panel, its rows kind: a source script
;;;; prints the rows as JSON, the panel filters them, and the chosen row's id goes
;;;; to an orrery command, after the id of an action picked from an action query.
;;;; The pickers here and in desktop.lisp share OPEN-PICKER; the scripts they list
;;;; from are in bin/, next to this file.

(defparameter *config-bin*
  (uiop:native-namestring
   (merge-pathnames "bin/" (uiop:pathname-directory-pathname (truename *load-pathname*))))
  "Where the picker source scripts live, as an absolute native path: the argv
goes to exec, so no ~ and no type borrowed from this file's .lisp.")

(defun config-script (name) (concatenate 'string *config-bin* name))

(defun json-object (&rest fields)
  "The JSON object of FIELDS, a name and a value for each."
  (alexandria:plist-hash-table fields :test #'equal))

(defun open-picker (prompt source &key flags actions action refresh paged preview query-source alternate)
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
                     (apply #'json-object
                            "kind" "rows" "prompt" prompt
                            "source" (argv source) "action" (argv action)
                            (append
                             (and actions (list "actions" (argv actions)))
                             (and preview (list "preview" (argv preview)))
                             (and flags
                                  (list "flags"
                                        (map 'vector (lambda (flag)
                                                       (json-object "key" (first flag) "arg" (second flag)
                                                                    "label" (third flag)
                                                                    "on" (and (fourth flag) t)))
                                             flags)))
                             (and query-source (list "querySource" t))
                             (and alternate (list "alternate" (argv alternate)))
                             (and refresh (list "refresh" refresh))
                             (and paged (list "paged" t))))))))))

(defun go-to-tagged-window (key value command app-id)
  "Focus the window whose attribute KEY is VALUE, or run COMMAND and tag the window
it opens so. APP-ID is that window's: no other new window waits to be recognised."
  (let ((window (first (windows-with-attribute key value))))
    (if window
        (focus-window window)
        (spawn command :attributes (list (cons key value)) :app-id app-id))))

;;;; Emacs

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

(defun emacs-editor (&key directory file)
  "The argv that opens Emacs, the shape orrery's *EDITOR* takes. On FILE: in an
Emacs frame of the current context, focused first so Emacs selects it, or in a new
frame when the context has none. Without one: a new frame, in Dired on DIRECTORY
when there is one."
  (let ((window (and file (first (context-emacs-windows))))
        (operand (or file (and directory (directory-name directory)))))
    (when window (focus-window window))
    `("emacsclient" ,(if window "-n" "-nc") ,@(and operand (list "--" operand)))))

(defcommand open-emacs-window ()
  "Open an Emacs frame, visiting the current project's working directory in Dired."
  (spawn (uiop:escape-shell-command (emacs-editor :directory (current-working-directory)))))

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
                   (directory-name (or directory "~"))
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

;;;; Text for a terminal's prompt

(defun ghostty-input (command)
  "Ghostty's option that types COMMAND at its prompt, not run: the raw: text of its
input option takes Zig string escapes, so backslashes double."
  (format nil "--input=raw:~A"
          (with-output-to-string (out)
            (loop for c across command
                  do (when (char= c #\\) (write-char c out))
                     (write-char c out)))))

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
