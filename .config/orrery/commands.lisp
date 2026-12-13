;; maybe we should define our own namespace but
;; let's not stand on ceremony
(in-package :orrery)

(defcommand test-command ()
  "this is a test"
  (print "testing"))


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

;; Cycling a strip's column width (IMP-018's idea, where the width is one param).
;; run-h reads :width from the root's run-h entry and every column reads that
;; same number, so this steps one value rather than a weight per child.
(defparameter *strip-widths* '(1/5 1/4 1/3 1/2 2/3)
  "The widths STRIP-WIDTH-CYCLE steps a strip's columns through, as a share of
the cell, in order.")

(defun next-width (current widths)
  "The width after CURRENT in WIDTHS, the first after the last; the first when
CURRENT is not one of them."
  (or (second (member current widths)) (first widths)))

;; Through call-in-wm so it is safe from SLY as well as from a key: a tree write
;; belongs to the WM thread (orrery ADR-002).
(defcommand strip-width-cycle ()
  "Step the current cell's strip columns to the next width in *STRIP-WIDTHS*.
A root that is not a strip is left alone."
  (call-in-wm
   (lambda ()
     (let* ((cell (presented-cell))
            (root (tree-container-of (cell-tree cell) :root)))
       (when (and (container-p root) (eq 'run-h (container-rule root)))
         (let ((width (next-width (getf (rule-params root) :width 1/2)
                                  *strip-widths*)))
           (edit-tree cell
                      (lambda (tree) (tree-set-param tree :root :width width)))))))))

;;;; Accordion (orrery IDE-021, promoted by SL-024): the container's focused
;;;; child fills it while its siblings fold to strips — those before it above,
;;;; those after it below, so child order reads top to bottom (xmonad's
;;;; concertina, not i3's stacking). The rule is orrery's own now, ORRERY:ACCORDION,
;;;; with its traits and its strip chrome; the parameters are unchanged:
;;;;   :strip-height 28   how tall a strip is, in pixels
;;;;   :fold :hide       leave each strip's band empty instead of the window

;; Both go through call-in-wm so they are safe from SLY as well as from a key:
;; a rule write is a tree write, and the WM thread owns the tree (ADR-002).
(defcommand fold ()
  "Fold the container the selection stands for into a concertina. Cycle the
container's rule (Super+w) to leave it."
  (call-in-wm (lambda () (set-rule 'accordion))))

(defcommand fold-root ()
  "Fold the current cell's root into a concertina."
  (call-in-wm (lambda () (set-rule 'accordion :root))))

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

(defun plan-inputs (wm &optional (cell (presented-cell wm)))
  "What a plan of CELL is evaluated from -- PLAN-INPUTS, with the style narrowed
to the one CELL's context asks for."
  (multiple-value-bind (area history style camera) (bare-plan-inputs wm cell)
    (declare (ignore style))
    (values area history (context-style wm cell) camera)))

;;;; Two keys, and neither needs a (refresh): a command runs in a manage
;;;; sequence before that sequence arranges, and SET-STYLE says it arranges in
;;;; the sequence carrying it.
;;;; The binds sit here, not with the others below, so this prototype lifts out
;;;; whole.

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

;;;; Pin and unpin (orrery SL-029, DEC-266 and DEC-268), a prototype: commands
;;;; prove themselves here before they move into src/ (DEC-223, PRD-003). The
;;;; pinned context floats its windows over every context; to pin a window is
;;;; to move it there, to unpin it is to move it back. Both are unbound. Both go
;;;; through call-in-wm so they are safe from SLY as well as from a key.
;;;; What they reach that the facade does not export, each a gap to promote or
;;;; to export: MOVE-TO-CONTEXT, TOGGLE-FLOATING-IN-CONTEXT, CELL-CONTEXT,
;;;; CURRENT-SEAT and WINDOW-ID (orrery.wm's, inherited here), and FOCUSED-WINDOW and
;;;; FLOAT-FOCUSED-P (orrery.commands' own, reached with ::).

(defcommand pin ()
  "Move the focused window to the pinned context, floating it first if it is a
tile. A tile whose box cannot be made is left alone. Answers what
MOVE-TO-CONTEXT did."
  (call-in-wm
   (lambda ()
     (let* ((window (orrery.commands::focused-window))
            (seat (current-seat))
            (source (and window (cell-context *wm* (showing-cell window)))))
       (when (and source
                  (or (orrery.commands::float-focused-p)
                      (toggle-floating-in-context *wm* seat (list window) source)))
         (move-to-context *wm* seat window (pinned-context) source))))))

(defcommand unpin ()
  "Move the focused pin to the current context, and say what MOVE-TO-CONTEXT
did: moved it, or only unpinned it because the current context already held
it. Answers that outcome."
  (call-in-wm
   (lambda ()
     (let* ((window (orrery.commands::focused-window))
            (outcome (and window
                          (move-to-context *wm* (current-seat) window
                                           (current-context) (pinned-context)))))
       (case outcome
         (:moved (warn "unpin: moved window ~A into the current context."
                       (window-id window)))
         (:detached (warn "unpin: the current context already held window ~A; only unpinned it."
                          (window-id window))))
       outcome))))
