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

;;;; Actions read from the command table (orrery RFC-010, experiment 2), a
;;;; prototype. An action on a type of thing is a command whose first parameter
;;;; has that type, so a picker's action list is a query over the table, not a
;;;; list written beside each picker. To add an action, write the command. The
;;;; command's summary line is the action's title.
;;;; - Gaps: DEFINE-PARAMETER-TYPE is the session layer's and the table's readers
;;;;   are the model's; the facade exports neither.
;;;; - Not answered here: an action that applies to some things of a type only
;;;;   (RFC-010 charter Q2). TARGET is taken for that and ignored.

(defun action-on-p (entry type)
  "True when ENTRY is a command whose first parameter is required and of the type
named TYPE, a wire name."
  (let ((first (first (orrery.model:entry-parameters entry))))
    (and (eq :command (orrery.model:entry-kind entry))
         first
         (not (orrery.model:parameter-optional-p first))
         (string= type (orrery.model:wire-name (orrery.model:parameter-type first))))))

(defquery actions ((type string) (target string))
  "The commands that act on a thing of TYPE, the one named visit-TYPE first: the
default."
  (:fields (id :string) (title :string))
  (:line id title)
  (declare (ignore target))
  (let ((default (format nil "visit-~A" type)))
    (flet ((name (entry) (orrery.model:wire-name (orrery.model:entry-name entry))))
      (loop for entry in (stable-sort
                          (remove-if-not (lambda (entry) (action-on-p entry type))
                                         (orrery.model:table-entry-list orrery.model:*serving-table*))
                          (lambda (a b) (and (string= default (name a)) (string/= default (name b)))))
            collect (list :id (name entry)
                          :title (or (orrery.session:documentation-summary
                                      (orrery.model:entry-documentation entry))
                                     (name entry)))))))

(defparameter *run-action*
  '("sh" "-c" "exec orrery \"$2\" \"$1\"" "orrery-action")
  "A picker's action for a row whose actions come from the ACTIONS query: the
picker adds the row's id, then the chosen action's, a command name, and this
runs that command on the id.")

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
Its tag is the attribute \"emacs/role\": ROLE, then the project's ID if there is one."
  (go-to-tagged-window "emacs/role" (format nil "~A~@[ ~A~]" role (current-project-id))
                       (emacs-frame-running form (current-working-directory)) "emacs"))

(defparameter *emacs-dired-helper*
  (namestring (merge-pathnames "bin/orrery-dired.el" *load-truename*)))

(defcommand visit-emacs-dired ()
  "Go to the project's Dired frame, or open one."
  (let* ((role (format nil "dired~@[ ~A~]" (current-project-id)))
         (window (find-if (lambda (window)
                            (assoc "emacs/frame" (orrery.wm:window-attributes window)
                                   :test #'string=))
                          (windows-with-attribute "emacs/role" role))))
    (if window
        (focus-window window)
        (let* ((id (orrery.model:nanoid :size 20))
               (form (format nil "(progn (unless (featurep 'orrery-dired) (load ~S nil t)) (orrery-dired-open ~S))"
                             *emacs-dired-helper* id)))
          (spawn (emacs-frame-running form (current-working-directory))
                 :attributes (list (cons "emacs/role" role) (cons "emacs/frame" id))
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
;;;; opened through the picker are tagged "zmx/session".
;;;; A ▣ beside a session means Orrery has an open window for it.

;;;; Which sessions a window shows is read from the process table: a `zmx attach
;;;; NAME` process that descends from the window's client process. No party has to
;;;; say it, so it holds for a terminal opened by any means, for a session attached
;;;; from a shell, and it stops holding when the session is detached. A prototype
;;;; of orrery IMP-244 (RFC-013).
;;;; - A window just spawned has no such process yet; its "zmx/session" tag stands
;;;;   in until it does.
;;;; - Gaps: PROC-PARENT is the session layer's own; the whole table is read on
;;;;   each call, on the WM thread.

(defun process-argv (pid)
  "The arguments of process PID, a list of strings, or NIL when it is gone."
  (let ((text (ignore-errors
               (uiop:read-file-string (format nil "/proc/~D/cmdline" pid)))))
    (and text (uiop:split-string (string-right-trim '(#\Nul) text)
                                 :separator '(#\Nul)))))

(defun zmx-attached-session (argv)
  "The session ARGV attaches to when it is a `zmx attach` command, else NIL. The
name is the first argument that is neither --labels nor one of its KEY=VALUE."
  (destructuring-bind (&optional program verb &rest arguments) argv
    (and program (equal verb "attach")
         (equal "zmx" (file-namestring program))
         (find-if-not (lambda (argument)
                        (or (equal argument "--labels") (find #\= argument)))
                      arguments))))

(defun process-ancestry (pid)
  "PID and its ancestors, nearest first."
  (loop for current = pid then (orrery.session::proc-parent current)
        repeat 64
        while (and current (> current 1))
        collect current))

(defun zmx-clients ()
  "An alist of session name to the ancestry of a process attached to it, one for
each `zmx attach` process."
  (loop for directory in (uiop:subdirectories "/proc/")
        for pid = (parse-integer (car (last (pathname-directory directory)))
                                 :junk-allowed t)
        for session = (and pid (zmx-attached-session (process-argv pid)))
        when session collect (cons session (process-ancestry pid))))

(defun zmx-shown-sessions (window clients)
  "Names of the zmx sessions of CLIENTS that WINDOW's process is an ancestor of."
  (let ((pid (orrery.wm:window-pid window)))
    (and pid (remove-duplicates
              (loop for (session . ancestry) in clients
                    when (member pid ancestry) collect session)
              :test #'string=))))

(defun zmx-window-sessions (window &optional (clients (zmx-clients)))
  "Names of the zmx sessions WINDOW shows, else the one its launcher tagged it
with."
  (or (zmx-shown-sessions window clients)
      (let ((tag (cdr (assoc "zmx/session" (orrery.wm:window-attributes window)
                             :test #'string=))))
        (if (listp tag) tag (list tag)))))

(defun zmx-session-windows (session)
  "The windows that show SESSION."
  (let ((clients (zmx-clients)))
    (remove-if-not (lambda (window)
                     (member session (zmx-window-sessions window clients)
                             :test #'string=))
                   (orrery.wm:attachable-windows *wm*))))

(defquery zmx-open-windows ()
  "Session names for open Orrery windows, one per association."
  (:fields (id :string) (window :id))
  (:line id window)
  (loop with clients = (zmx-clients)
        for window in (orrery.wm:attachable-windows *wm*)
        append (loop for name in (zmx-window-sessions window clients)
                     collect (list :id name :window (orrery.wm:window-id window)))))

(defcommand set-zmx-session-attributes ((session string)
                                        (attributes orrery.commands::attributes))
  "Merge ATTRIBUTES, JSON text as SET-WINDOW-ATTRIBUTES takes, into the record of
every window that shows SESSION, and tag each with the session. Nothing to do
when no window shows it."
  (dolist (window (zmx-session-windows session))
    (orrery.wm:write-window-attributes window attributes)
    (orrery.wm:write-window-attributes
     window (orrery.model:parse-attributes
             (format nil "{\"zmx/session\":~S}" session)))))

(defparameter *zmx-forgotten*
  (orrery.model:parse-attributes
   "{\"zmx/session\":null,\"zmux/project\":null,\"zmux/state\":null}")
  "The patch that removes what zmux and the launcher wrote about a session.")

(defcommand report-zmx-windows ()
  "Bring every window's zmx attributes up to date. For each session a window
shows, have zmux write its project and state: zmx-state reads the labels and
calls back with SET-ZMX-SESSION-ATTRIBUTES, which covers a session that has not
reported since its window opened. A window whose process shows no session
loses those attributes: its terminal was detached (orrery RFC-013, question 2).
A window opened for a session an instant ago may lose its tag too; the
session's next report restores it."
  (loop with clients = (zmx-clients)
        for window in (orrery.wm:attachable-windows *wm*)
        for sessions = (zmx-shown-sessions window clients)
        if sessions
          append sessions into shown
        else
          when (orrery.wm:window-pid window)
            do (orrery.wm:write-window-attributes window *zmx-forgotten*)
        finally (dolist (session (remove-duplicates shown :test #'string=))
                  (spawn (list "zmx-state" "--window" session)))))

(defun zmx-preview-window (name)
  "The capturable terminal for NAME most recently focused by the querying seat."
  (let ((windows (remove-if-not #'orrery.wm:window-identifier
                                (zmx-session-windows name))))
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
context has none, then act on it: the commands on a ZMX-SESSION. A session's
project label is the project's name, not its ID: zmx-new asks the registry for
it (zmux IMP-020), and labels a repository the registry lacks by its own rule."
  (let ((project (let ((project (current-project)))
                   (and project (orrery.projects:project-name project)))))
    (call-in-wm #'leave-keymap)
    (call-in-wm #'report-zmx-windows)
    (open-picker (if project (format nil "zmx: ~A" project) "zmx")
                 (append (list (config-script "zmx-rows")) (and project (list "--project" project)))
                 :flags (and project '(("ctrl+o" "all" "all")))
                 :actions '("orrery" "--json" "actions" "zmx-session")
                 :action *run-action*
                 :preview (list (config-script "zmx-preview"))
                 :refresh 2)))

(orrery.session:define-parameter-type zmx-session
  :parse #'orrery.model:parse-string-argument)

(defun zmx-attach (name)
  (format nil "ghostty -e env -u ZMX_SESSION ZMX_SESSION_PREFIX= zmx attach ~A" (shell-quote name)))

(defparameter *zmx-terminal* "com.mitchellh.ghostty"
  "The app-id of the terminal a zmx session opens in.")

(defcommand visit-zmx-session ((session zmx-session))
  "Go to its window, else attach"
  (let ((window (first (zmx-session-windows session))))
    (if window (focus-window window) (attach-zmx-session session))))

(defcommand attach-zmx-session ((session zmx-session))
  "Attach in a new terminal"
  (spawn (zmx-attach session) :attributes (list (cons "zmx/session" session)) :app-id *zmx-terminal*))

(defcommand kill-zmx-session ((session zmx-session))
  "Kill"
  (spawn (format nil "zmx kill ~A" (shell-quote session))))
