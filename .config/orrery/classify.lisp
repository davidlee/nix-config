(in-package #:orrery-user)

;;;; Classifiers, predicates and a collection (orrery RFC-011), a prototype of
;;;; the positions taken there:
;;;; - A classifier is a function of a window: its value or NIL, and as a second
;;;;   value what decided. It reads its sources in order of trust: what the user
;;;;   declared, what the owning program asserted, then what can be inferred.
;;;; - A predicate is a boolean function, here a classifier compared with a value.
;;;; - Neither has a name outside Lisp. A picker or the shell reads the
;;;;   CLASSIFIED-WINDOWS query, where each classifier is a field, and chains its
;;;;   filters outside:
;;;;     orrery --json classified-windows \
;;;;       | jq 'map(select(.project == "orrery" and .state == "blocked"))'
;;;; - To correct a classification, declare it; a declaration is read first:
;;;;     orrery set-window-attributes @ID '{"user/project": "satan"}'
;;;; - No fact is read from a title: a title is whatever an application chose
;;;;   to print. A window nobody has described is left unclassified, not guessed.
;;;; - zmux writes zmux/project and zmux/state on the windows that show a session
;;;;   (zmux IMP-021; integrations.lisp finds the windows, orrery RFC-013).
;;;; - Gaps: an attribute already asserted needs none of this: the WINDOWS query
;;;;   serves every window's attributes. WINDOW-ATTRIBUTES, WINDOW-ID, WINDOW-CONTEXTS and
;;;;   ATTACHABLE-WINDOWS are ORRERY.WM's, not the facade's (orrery ISS-082), and
;;;;   CONTEXT-PROJECT-ID is internal.

(defun attribute (window key)
  "WINDOW's attribute KEY: a string, a list of strings, or NIL."
  (cdr (assoc key (orrery.wm:window-attributes window) :test #'string=)))

(defun classified (window keys &optional inference source)
  "WINDOW's value under the first of KEYS it holds, else what INFERENCE, a
function of the window, finds, else NIL. The second value is what decided: the
key, or SOURCE, a text that names the inference."
  (loop for key in keys
        for value = (attribute window key)
        when value
          do (return-from classified (values value key)))
  (let ((inferred (and inference (funcall inference window))))
    (and inferred (values inferred source))))

;;; Project. zmux/project is the registry's name for a declared project, and a
;;; context holds a project's ID, so the inference answers with the name too.

(defun context-project (window)
  "The name of the one project that the contexts holding WINDOW have, its ID
where the registry lacks it; NIL when they have none, or more than one. The
weakest evidence: a window parked in another project's context is taken for
that project's, so this cannot tell that a window is misplaced."
  (let ((ids (remove-duplicates
              (remove nil (mapcar #'orrery.commands::context-project-id
                                  (orrery.wm:window-contexts *wm* window)))
              :test #'string=)))
    (when (and ids (null (rest ids)))
      (let ((project (orrery.projects:find-project (first ids))))
        (if project (orrery.projects:project-name project) (first ids))))))

(defun project-of (window)
  "The name of WINDOW's project, and what decided it."
  (classified window '("user/project" "zmux/project")
              #'context-project "its context"))

;;; Agent state. Only what zmux asserted counts: a session that has not
;;; reported since its window opened has none until REPORT-ZMX-WINDOWS asks.

(defun agent-state (window)
  "The state of the agent in WINDOW in zmux's words (blocked, working, done,
failed), and what decided it."
  (classified window '("zmux/state")))

(defun blocked-p (window)
  "True when the agent in WINDOW waits for input."
  (equal "blocked" (agent-state window)))

;;;; Unshade the agents waiting for you (orrery IDE-020), a prototype. It goes
;;;; with MINIMISE-TIER: shade everything, then open what needs an answer.
;;;; - Gap: RESTORABLE-OCCURRENCES is internal, so windows of other contexts and
;;;;   hidden pads, which it leaves out, stay shaded.

(defcommand restore-blocked ()
  "Open every minimised window whose agent waits for input; the focus stays."
  (loop for (cell . window) in (orrery.commands::restorable-occurrences)
        when (blocked-p window)
          do (orrery.wm:restore-item cell window)))

;;; The collection

(defquery classified-windows ()
  "Every open window with what the classifiers make of it: its project and its
agent's state, each null when unclassified, and what decided each."
  (:fields (id :id) (title :string)
           (project :string) (project-source :string)
           (state :string) (state-source :string))
  (:line title project state id)        ; the designator last, as WINDOWS has it
  (loop for window in (orrery.wm:attachable-windows *wm*)
        collect (multiple-value-bind (project project-source) (project-of window)
                  (multiple-value-bind (state state-source) (agent-state window)
                    (list :id (orrery.wm:window-id window)
                          :title (window-title window)
                          :project project :project-source project-source
                          :state state :state-source state-source)))))

;;;; Mark the windows whose agent waits (orrery RFC-011, question 7), a
;;;; prototype: such a window's title bar, tab or folded strip, where it would
;;;; be drawn inactive, is filled with *BLOCKED-COLOUR*. In a shared tab bar its
;;;; label takes the colour. Derived from the attribute each time the bars are
;;;; drawn; nothing is stored and no layout changes.
;;;; - Gap: a style is the plan's, the same for every window, and nothing lets
;;;;   a function of a window vary it. So this wraps the model's own
;;;;   FRAME-COLOURS, which gives an embed's bar its frame's colours and is no
;;;;   extension point (orrery DEC-223). To undo:
;;;;     (sb-int:unencapsulate 'orrery.model::frame-colours 'window-marks)

(defparameter *blocked-colour* "#cc241d"
  "The fill of the inactive bar of a window whose agent waits for input.")

(defun mark-colours (subject state)
  "The (fill text) pair that marks the bar of SUBJECT in STATE, or NIL for none:
*BLOCKED-COLOUR* for a window whose agent waits, where its bar is inactive."
  (when (and (eq :inactive state)
             (orrery.wm::window-p subject)
             (blocked-p subject))
    (let ((fill (orrery.model::colour *blocked-colour*)))
      (list fill (orrery.model::legible-on fill)))))

(sb-int:unencapsulate 'orrery.model::frame-colours 'window-marks)
(sb-int:encapsulate
 'orrery.model::frame-colours 'window-marks
 (lambda (function subject state style)
   (or (ignore-errors (mark-colours subject state))
       (funcall function subject state style))))
