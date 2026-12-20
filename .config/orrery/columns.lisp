(in-package #:orrery-user)

;;;; Columns in a strip (orrery IMP-162), a prototype. Trialled 2026-12-21 to
;;;; decide whether to keep it.
;;;;
;;;; In a strip (a run-h root), a column is a root child; one holding several
;;;; windows is a container of the column rule. Three changes:
;;;;
;;;; 1. Plain move (Super+Shift+arrows) along the strip swaps whole columns, as
;;;;    in an accordion (ISS-036), and no longer dives into a neighbouring column.
;;;;    A window inside a column still leaves it, as before.
;;;; 2. JOIN-OR-LEAVE (Super+Ctrl+arrows, in bindings.lisp), along the strip:
;;;;      in a column        -> leave it, a column of its own on SIDE of it
;;;;      next to a column   -> join it, where the column's entry policy says
;;;;      next to a window   -> make a column of the two, under the column rule
;;;;    Across the strip (Up/Down in run-h) it is plain move: in a run-v,
;;;;    Up/Down would join and leave and Left/Right would move.
;;;; 3. A split across the strip (Super+s Down) makes a column of the column
;;;;    rule, not share-v.
;;;;
;;;; The column rule: the root's :column-rule param, else *COLUMN-RULE*.
;;;;   (setf *column-rule* 'accordion)   ; or share-v, tabbed
;;;;
;;;; Gaps (each orrery:: reach below is one):
;;;; - rule traits have no extension point, so change 1 replaces run-h's whole
;;;;   traits entry from here;
;;;; - the rule of a container made beside a window is SIDE-RULE, which sees
;;;;   only the side, so change 3 redefines INSERT-BESIDE. The fix in source is
;;;;   one seam, (beside-rule container side), for split, group and wrap;
;;;; - a root's params cannot be set from the config, so :column-rule is read
;;;;   but only settable at the REPL.

(defvar *column-rule* 'share-v
  "The rule of a column made in a strip whose root has no :column-rule param.")

(defun column-rule (root)
  "The rule of a column made in ROOT, a strip."
  (getf (orrery.model::rule-params root) :column-rule *column-rule*))

(defun strip-along-p (tree side)
  "True when TREE is a container of a root-only rule, a strip, and SIDE runs
along its axis."
  (and (orrery.model::container-p tree)
       (let ((rule (orrery.model::container-rule tree)))
         (and (orrery.model::rule-root-only-p rule)
              (orrery.model::axis-step (orrery.model::rule-axis rule) side)))))

;;; 1. Plain move swaps columns

(setf (orrery.model::rule-traits 'orrery.model::run-h)
      (orrery.model::rule-traits-with (orrery.model::rule-traits 'orrery.model::run-h)
                                      :step 'orrery.model::accordion-step))

;;; 2. Join or leave

(defun join-column (strip child side inputs)
  "STRIP with its member CHILD joined to the column on SIDE: entered when that
column is a container, else grouped with it under COLUMN-RULE. STRIP itself at
its end."
  (let ((neighbour (orrery.model::neighbour
                    (orrery.model::container-children strip) child
                    (orrery.model::side-direction (orrery.model::container-rule strip) side))))
    (cond ((null neighbour) strip)
          ((orrery.model::container-p (orrery.model::child-item neighbour))
           (orrery.model::normalise
            (orrery.model::take-step strip child (list :before neighbour) side inputs)))
          (t (let ((item (orrery.model::child-item child))
                   (other (orrery.model::child-item neighbour)))
               (orrery.model::tree-group strip other
                                         (orrery.model::side-ordered side item other)
                                         (column-rule strip)))))))

(defun leave-column (strip lineage side)
  "STRIP with the head of LINEAGE, (item parent … column STRIP), taken out of
its column and placed on SIDE of it as a column of its own."
  (let* ((inner (butlast lineage))      ; (item parent … column)
         (column (car (last inner)))
         (holder (orrery.model::find-child (orrery.model::container-children strip)
                                           column))
         (child (orrery.model::find-child
                 (orrery.model::container-children (second inner)) (first inner)))
         (vacated (orrery.model::vacate (rest inner) child))
         (placed (orrery.model::place-child
                  (orrery.model::container-children strip)
                  (orrery.model::fresh-child child)
                  (list (if (eq :next (orrery.model::side-direction
                                       (orrery.model::container-rule strip) side))
                            :after :before)
                        holder))))
    (orrery.model::normalise
     (orrery.model::replace-children
      strip (orrery.model::with-item placed holder vacated)))))

(defun column-join-or-leave (tree item side &rest inputs)
  "TREE with ITEM joined to the column on SIDE, or out of its own: see the
banner. Plain TREE-MOVE where TREE is not a strip or SIDE runs across it."
  (let ((lineage (orrery.model::lineage tree item)))
    (cond ((not (and (rest lineage) (strip-along-p tree side)))
           (apply #'orrery.model::tree-move tree item side inputs))
          ((eq (second lineage) tree)
           (join-column tree (orrery.model::find-child
                              (orrery.model::container-children tree) item)
                        side inputs))
          (t (leave-column tree lineage side)))))

(defun join-or-leave (side)
  "In a strip, join the selection to the column on SIDE, or take it out of its
own; elsewhere, and across the strip, MOVE."
  (let ((tree (orrery.wm::cell-holding-tree (orrery.commands::focused-cell)
                                            (orrery.commands::focused-window))))
    (if (and (strip-along-p tree side)
             (not (orrery.commands::whole-float-selected-p))
             (not (orrery.commands::selected-embed)))
        (let ((inputs (list :history (orrery.commands::seat-focus-history
                                      (orrery.commands::current-seat)
                                      (orrery.commands::focused-cell))
                            :entry-policy orrery.commands::*entry-policy*)))
          (orrery.commands::edit-selected-item
           (lambda (tree item)
             (values (apply #'column-join-or-leave tree item side inputs)))))
        (orrery.commands::move side))))

(orrery.commands::define-side-commands join-or-leave (side)
    "Join the column on the ~A side, or leave this one; across a strip, move."
  (join-or-leave side))

;;; 3. Splits across a strip make a column of the column rule

(defun beside-rule (container side)
  "The rule of a container made beside a child of CONTAINER on SIDE: the column
rule in a strip, else SIDE-RULE."
  (if (orrery.model::rule-root-only-p (orrery.model::container-rule container))
      (column-rule container)
      (orrery.model::side-rule side)))

;; orrery's own, with SIDE-RULE replaced by BESIDE-RULE
(defun orrery.model::insert-beside (container new target-child side)
  "CONTAINER with the child NEW beside its member TARGET-CHILD on SIDE: at the
container position its beside handler gives, or, given nil, grouped with
TARGET-CHILD in a new container of BESIDE-RULE (see GROUP-CHILDREN).
Redefined by the user's config (columns.lisp)."
  (let ((container-position
          (funcall (orrery.model::rule-handler (orrery.model::container-rule container)
                                               :beside)
                   container target-child side)))
    (if container-position
        (orrery.model::insert-at container new container-position)
        (orrery.model::replace-children
         container
         (orrery.model::group-children (orrery.model::container-children container)
                                       target-child
                                       (orrery.model::side-ordered side new target-child)
                                       (beside-rule container side))))))
