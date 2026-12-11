(in-package #:orrery)

;;;; The tail of MOVE: what to do when a move stops (orrery RFC-004 T9, a
;;;; prototype). MOVE returns nil when something moved, else why not
;;;; (orrery ISS-029): (:no-subject), (:no-candidate), or (:inadmissible
;;;; CONSTRAINT RULE) with CONSTRAINT :no-axis, :along-axis or :root-only.
;;;; To try another tail, (setf *move-tail* (lambda (stop side) ...)) from SLY
;;;; and press the key again; reloading this file puts this one back.
;;;; Needs the running image to have the TREE-MOVE that returns a stop: until
;;;; then MOVE returns nil and the tail never runs.
;;;; Gaps this marks: no cell "on the output to the right", so the next context
;;;; stands in for it; no exported way to send a window to the front of its row.

;; WRAP-ROOT-ANYWAY does what orrery's WRAP-ROOT refuses for a root with no
;; axis (orrery DEC-175): the window leaves the tree and sits beside all of it
;; in a new root, share-h for :left and :right, share-v for :top and :bottom.
;; Internal reaches, each a gap: no exported wrap that takes an override, and
;; no exported edit of the focused window's tree.
(defun wrap-root-anyway (tree window side)
  "TREE with WINDOW taken out and placed beside the whole of it on SIDE."
  (let ((child (orrery.model::tree-child tree window)))
    (orrery.model::normalise
     (orrery.model::container
      (orrery.model::side-rule side)
      :children (orrery.model::side-ordered
                 side
                 (orrery.model::fresh-child child)
                 (orrery.model::child
                  (orrery.model::tree-remove-windows tree (list window))))))))

(defparameter *move-tail*
  (lambda (stop side)
    ;; A master-stack (or tabbed, or overlay) root stops a move outwards with
    ;; :no-axis: wrap it, so the window is pushed out beside the layout.
    (when (eq (second stop) :no-axis)
      (orrery.commands::edit-focused-window #'wrap-root-anyway side)))
  "Called with MOVE's stop and the side when a move did nothing.")

(defun move-then-tail (side)
  "Move the selected item towards SIDE; when nothing moved, run *MOVE-TAIL*."
  (let ((stop (move side)))
    (when stop
      (funcall *move-tail* stop side))))



;;;; A window that enters a master-stack from above or below becomes the
;;;; master (orrery IMP-120, a prototype). Orrery's own entry puts it last, at
;;;; the bottom of the stack; from the left or right it is unchanged. One
;;;; internal reach: MASTER-STACK-ENTRY, to keep the sideways answers.
;;;; To go back: (setf (rule-traits 'master-stack) *master-stack-traits*).

(defun master-stack-entry-as-master (container side &rest inputs)
  "Master-stack's entry, but a window travelling :top or :bottom becomes the
master."
  (if (member side '(:top :bottom))
      :first
      (apply 'orrery.model::master-stack-entry container side inputs)))

(defvar *master-stack-traits* (rule-traits 'master-stack)
  "Master-stack's traits as orrery shipped them.")

(let ((traits *master-stack-traits*))
  (setf (rule-traits 'master-stack)
        (make-rule-traits :axis (rule-traits-axis traits)
                          :transparent-p (rule-traits-transparent-p traits)
                          :move-edge (rule-traits-move-edge traits)
                          :step (rule-traits-step traits)
                          :beside (rule-traits-beside traits)
                          :entry 'master-stack-entry-as-master
                          :mirror (rule-traits-mirror traits)
                          :reserve (rule-traits-reserve traits))))

;;;; Introspection, from SLY: (show-tree) for the current context, (show-tree 5)
;;;; for the fifth. Prints the server's own tree query (SPEC-001), so
;;;; `$ orrery tree` and this agree; only the printing is the config's. Runs on
;;;; the WM thread through CALL-IN-WM, so it is safe off it.

(defun show-tree (&optional position)
  "Print the tree of the context at 1-based POSITION, the current one by default."
  (dolist (item (call-in-wm (lambda () (orrery.commands::tree position))))
    (format t "~a~%" (getf item :text)))
  (values))
