;; maybe we should define our own namespace but
;; let's not stand on ceremony
(in-package :orrery)

(defcommand toggle-share ()
  "The container the selection stands for: side by side, or stacked."
  (let ((*rules* '(share-h share-v)))
    (cycle-rule)))

;; A container already in another rule (master-stack, overlay, tabbed) goes to
;; share-h first, then toggles. Same for the root:
;;   (defcommand toggle-root-share () (let ((*rules* '(share-h share-v))) (cycle-root-rule)))

;; A scrolling strip of third-width columns at the root (orrery SL-020). Width
;; is a param of the strip's root, not a global default; it stays with the
;; root's run-h entry when the root's rule is cycled away and back.
(defcommand strip ()
  "Make the current cell's root a strip of columns a third of the screen wide."
  (set-rule 'run-h :root)
  (edit-tree (presented-cell) (lambda (tree) (tree-set-param tree :root :width 1/3))))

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


;;;; Per-context title bars (orrery IMP-116, a prototype for SL-026, decided
;;;; prototype-first and not designed). :title-bars above holds for every
;;;; window; this table overrides it per context, by name:
;;;;   ("browser" . nil)   titles off in that context, whatever is above
;;;;   ("code" . t)        titles on there, whatever is above
;;;; A context it does not name keeps the setting above, and so does a context
;;;; with no name and a cell that is no context's. To see the names:
;;;;   (mapcar #'context-name (context-sequence *wm*))
;;;; An entry is absolute, not relative: with :title-bars nil above, a lone
;;;; ("code" . t) gives titles only there. The table is read when a cell is
;;;; planned, so an edit takes effect at the next manage sequence: from SLY,
;;;; (push '("browser" . nil) *context-title-bars*) then (refresh); here, edit
;;;; below and reload. What it reaches: PLAN-INPUTS, an exported function,
;;;; redefined because a plan's style has no per-context form yet (DEC-036).
;;;; Nothing internal: the gap is a missing extension point, not an export.
;;;;
;;;; Three layers, each beating the one before it: the pin the session key set
;;;; (*CONTEXT-TITLE-BAR-PINS*, by context, named or not, and forgotten on a
;;;; reload), the names in *CONTEXT-TITLE-BARS*, and :title-bars above.
;;;;   Super+Ctrl+b   pin the current context to the opposite of what it shows
;;;;   Super+Shift+b  flip the setting above, which every unpinned, unnamed
;;;;                  context follows

(defparameter *context-title-bars*
  '()  ; such as (("browser" . nil) ("code" . t))
  "Per-context :title-bars, (NAME . on-or-off), for the contexts a key has not
pinned. A context not named here keeps *STYLE*'s setting; a value other than T
or NIL counts as on.")

(defparameter *context-title-bar-pins*
  '()
  "What TOGGLE-CONTEXT-TITLE-BARS has pinned this session, (CONTEXT . on-or-off)
in the order pinned: it beats both the names above and *STYLE*'s setting, and a
reload of this file forgets it.")

(defvar *title-bar-styles* nil
  "The styles derived from *STYLE* for the two title-bar settings: (source, on,
off). Plans and drags compare styles with EQ, so each of the two must be one
object for as long as the *STYLE* it came from.")

;; The unwrapped PLAN-INPUTS, taken once: a reload wraps this again, not the
;; last wrapper.
(unless (fboundp 'bare-plan-inputs)
  (setf (symbol-function 'bare-plan-inputs) (symbol-function 'plan-inputs)))

(defun context-titles-p (wm cell)
  "Whether CELL's context has titles: its pin in *CONTEXT-TITLE-BAR-PINS*, else
its entry in *CONTEXT-TITLE-BARS*, else *STYLE*'s :title-bars."
  (let* ((context (cell-context wm cell))
         (name (and context (context-name context)))
         (pin (assoc context *context-title-bar-pins* :test #'eq))
         (entry (and name (assoc name *context-title-bars* :test #'equal))))
    (cond (pin (not (null (cdr pin))))
          (entry (not (null (cdr entry))))
          (t (style-title-bars *style*)))))

(defun title-bar-styles ()
  "The two styles of *STYLE*'s chrome that differ only in :title-bars, as
(source on off), made once per *STYLE*."
  (unless (eq (first *title-bar-styles*) *style*)
    (setf *title-bar-styles*
          (list *style*
                (style-with *style* :title-bars t)
                (style-with *style* :title-bars nil))))
  *title-bar-styles*)

(defun context-style (wm cell)
  "The style a plan of CELL reads: *STYLE* itself when CELL's context asks for
what *STYLE* gives, else *STYLE* with the other :title-bars -- the same object
on every call until *STYLE* changes, so a plan stays current and a drag is not
ended by a style it has not seen."
  (let ((on-p (context-titles-p wm cell)))
    (if (eq on-p (style-title-bars *style*))
        *style*
        (let ((variants (title-bar-styles)))
          (if on-p (second variants) (third variants))))))

(defun plan-inputs (wm &optional (cell (presented-cell wm)) &rest more)
  "What a plan of CELL is evaluated from -- PLAN-INPUTS, with the style narrowed
to the one CELL's context asks for. Every other argument and value passes
through as it is, however many there are."
  (let ((inputs (multiple-value-list (apply #'bare-plan-inputs wm cell more))))
    (setf (third inputs) (context-style wm cell))
    (values-list inputs)))

;;;; Two keys, and neither needs a (refresh): a command runs in a manage
;;;; sequence before that sequence arranges, and SET-STYLE says it arranges in
;;;; the sequence carrying it.
;;;; The binds are in bindings.lisp.

(defcommand toggle-title-bars ()
  "Give every window a title, or take them all away. A context pinned or named
keeps its own setting, because that is what a pin is for, and SET-STYLE's new
default is what the rest follow; a reload of this file puts the default back."
  (set-style :title-bars (not (style-title-bars *style*))))

(defun pin-context-titles (wm cell)
  "Pin titles in CELL's context the other way round from what it shows now, and
answer the setting pinned. A second pin changes the one already there, so the
key flips whatever a pin, a name or the setting above gave."
  (let* ((context (cell-context wm cell))
         (on-p (not (context-titles-p wm cell)))
         (pin (assoc context *context-title-bar-pins* :test #'eq)))
    (if pin
        (setf (cdr pin) on-p)
        (setf *context-title-bar-pins*
              (cons (cons context on-p) *context-title-bar-pins*)))
    on-p))

(defcommand toggle-context-title-bars ()
  "Pin titles the other way round in the current context, ahead of the table and
the setting above. Memory only: a reload of this file forgets the pin."
  (call-in-wm (lambda () (pin-context-titles *wm* (presented-cell *wm*)))))

;;;; Gaps, on one key. :inner-gap above is what a reload restores; this keeps it
;;;; aside while it is 0, so one press takes the gaps away and the next gives
;;;; them back as wide as they were, wherever SET-STYLE has since put them.
;;;; :nested-gap goes with it -- 0 to close, nil to open, which is the style's
;;;; own word for "as :inner-gap" and what the style block above says, so the
;;;; key and that setting cannot disagree. Both gaps move on the first press
;;;; after a reload, because the nested one is not 0 at rest.

(defparameter *saved-inner-gap* (style-inner-gap *style*)
  "The :inner-gap to put back when TOGGLE-GAPS opens the gaps again: what the
style block above sets, until the gap is taken away. A reload puts it back.")

(defcommand toggle-gaps ()
  "Close the gaps between windows, or open them again as wide as they were,
a nested container's children gapped with them."
  (let ((gap (style-inner-gap *style*)))
    (if (plusp gap)
        (progn (setf *saved-inner-gap* gap)
               (set-style :inner-gap 0 :nested-gap 0))
        (set-style :inner-gap *saved-inner-gap* :nested-gap nil))))


;; Layout rule by key (Super+o, bindings.lisp). A run of several items is grouped
;; under the rule (GROUP-SPAN); anything else sets the rule of the container the
;; selection stands for: a selected container itself, else the focused window's
;; parent (SET-RULE). Reaches ORRERY.COMMANDS::SELECTED-RUN: a gap, a promotion
;; candidate if it proves itself.
(defun apply-rule (rule)
  "Group the selection's run under RULE when it spans several items, else set
the rule of the container the selection stands for."
  (if (rest (orrery.commands::selected-run))
      (group-span rule)
      (set-rule rule)))

;; MOVE-WINDOW takes the window before the destination, so a key cannot pass it a
;; destination alone. Reaches ORRERY.COMMANDS::FOCUSED-WINDOW: a gap.
(defun move-focused-window (destination)
  "Move the focused window to the context DESTINATION, and stay here."
  (move-window (orrery.commands::focused-window) destination))

;; Minimise a whole layer, a prototype. The layer is the tier the keyboard is
;; in: the base tiles or floats, the pinned floats, or the shown pad's. Bind it
;; with an argument (IMP-019): '(minimise-tier :others) keeps the focused window
;; open, '(minimise-tier :all) minimises it too. Reaches
;; ORRERY.COMMANDS::FOCUSED-WINDOW and FOCUSED-CELL, and
;; ORRERY.MODEL::FIND-BY-WIRE-NAME: promotion candidates. A
;; window minimised in the pinned or a pad tier is out of RESTORE-LAST's reach,
;; which reads the current context's cell only: a gap.
(defparameter *minimise-scopes* '(:others :all)
  "What MINIMISE-TIER takes: every window of the layer but the focused one, or
every window.")

(define-parameter-type minimise-scope
  :parse (lambda (value) (orrery.model::find-by-wire-name value *minimise-scopes*)))

(defun focused-tier ()
  "The tier of the focused cell that holds the focused window, or NIL."
  (let ((window (orrery.commands::focused-window))
        (cell (orrery.commands::focused-cell)))
    (find-if (lambda (tier) (tier-focus tier window cell))
             (cell-tiers *wm* cell :plans nil))))

(defcommand minimise-tier ((scope minimise-scope))
  "Minimise the windows of the layer the keyboard is in: tiles, floats, pinned
or the shown pad. SCOPE others keeps the focused window open; all minimises it
too, and the keyboard falls to the next open window."
  (alexandria:when-let ((tier (focused-tier)))
    (let ((keep (and (eq scope :others) (orrery.commands::focused-window))))
      (dolist (window (remove keep (tier-windows tier)))
        (minimise-item *wm* (tier-cell tier) window)))))
