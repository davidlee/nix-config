(in-package #:orrery-user)

;;;; Float shadow, by eye (orrery IMP-119, SL-023 step 1), a prototype. The
;;;; style's :float-shadow is (offsets colour): one positive integer per layer,
;;;; its reach right and down alike, and one colour whose last byte is the
;;;; opacity, so layers darken where they overlap. SET-STYLE shows at once, so
;;;; from SLY:
;;;;   (float-shadow)                        ; the shipped look: 3 and 6 at 8%
;;;;   (float-shadow :opacity 0.3)           ; the same reach, darker
;;;;   (float-shadow :offsets '(4 10 20))    ; three layers
;;;;   (float-shadow :colour "#1a1a2e" :opacity 0.2)
;;;;   (float-shadow :offsets nil)           ; none
;;;;   (float-shadow :offset '(2 2))         ; thrown 2 px right and down
;;;; What it cannot do yet, because the style value has no room for it: a colour
;;;; per layer (SL-023's D2 — source work, not config). OFFSET reaches into the
;;;; model, orrery.model::*shadow-offset*, for the same reason: D3.

(defun float-shadow (&key (offsets '(3 6)) (opacity 0.08) (colour "#000000")
                       (offset '(2 2)))
  "Set the whole float shadow: one layer per element of OFFSETS, the pixels it
reaches right and down, each filled with COLOUR, an \"#rrggbb\" string, at
OPACITY, a real in [0, 1]. OFFSETS nil casts none. OFFSET, (x y), throws the
shadow that far right and down from the border box before its layers grow it,
so its ends stand in from the box's left and top edges; two non-negative
integers, kept in the model, not the style. Returns the new style."
  (unless (and (= 2 (length offset))
               (every (lambda (n) (and (integerp n) (<= 0 n))) offset))
    (error "float-shadow: OFFSET must be two non-negative integers: ~S" offset))
  (setf orrery.model::*shadow-offset* offset)
  (set-style :float-shadow
             (and offsets
                  (list offsets
                        (format nil "~a~2,'0x" colour
                                (round (* 255 (min 1 (max 0 opacity)))))))))

;;;; Unshade the agents waiting for you (orrery IDE-020), a prototype. zmux ends
;;;; a terminal's title with a mark for its agent's state, and "🔔" is blocked.
;;;; It goes with MINIMISE-TIER: shade everything, then open what needs an answer.
;;;; - Only zmux's titles count: pi sets its own ("π - orrery"), so is missed.
;;;; - Gap: RESTORABLE-OCCURRENCES is internal, so windows of other contexts and
;;;;   hidden pads, which it leaves out, stay shaded.

(defparameter *blocked-mark* "| 🔔"
  "What the title of a terminal ends with while its agent waits for input.")

(defun blocked-p (window)
  "True when the agent in WINDOW waits for input, by its title."
  (let ((title (window-title window)))
    (and title (uiop:string-suffix-p title *blocked-mark*))))

(defcommand restore-blocked ()
  "Open every minimised window whose agent waits for input; the focus stays."
  (loop for (cell . window) in (orrery.commands::restorable-occurrences)
        when (blocked-p window)
          do (orrery.wm:restore-item cell window)))

;;;; One command per tier for VISIBILITY-MODE (bindings.lisp), a prototype. The
;;;; key help leaves out the summary of rows that share a command, so three rows
;;;; of (toggle-show-tier TIER) showed none; a name of its own gives each one.

(defcommand toggle-floats ()
  "Show the current context's floating windows, or hide them."
  (toggle-show-tier :floats))

(defcommand toggle-pins ()
  "Show the pinned windows, or hide them."
  (toggle-show-tier :pinned))

(defcommand toggle-pad ()
  "Show the current pad, or hide it."
  (toggle-show-tier :pad))

(defcommand show-desktop ()
  "Hide the current pad, uncovering the tiles beneath."
  (hide-tier :pad))
