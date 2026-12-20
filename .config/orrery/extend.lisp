(in-package #:orrery-user)

;;;; Introspection, from SLY: (show-tree) for the current context, (show-tree 5)
;;;; for the fifth. Prints the server's own tree query (SPEC-001), so
;;;; `$ orrery tree` and this agree; only the printing is the config's. Runs on
;;;; the WM thread through CALL-IN-WM, so it is safe off it.

(defun show-tree (&optional position)
  "Print the tree of the context at 1-based POSITION, the current one by default."
  (dolist (item (call-in-wm (lambda () (orrery.commands::tree position))))
    (format t "~a~%" (getf item :text)))
  (values))

;;;; Sharing binds between keymaps (a prototype for orrery's transparent
;;;; keymaps). Both copy when called: change a shared keymap from SLY and the
;;;; includes must run again, as reloading the config does. DEFKEYMAP resets its
;;;; keymap, so call these after it, and bind any overrides after these.
;;;;   (defkeymap navigation)
;;;;   (bind-arrows '("Super+") "focus" :keymap 'navigation)
;;;;   (include-keymap 'navigation 'resize-mode)

(defun include-keymap (from into)
  "Add every binding of the keymap variable FROM to the keymap variable INTO.
INTO keeps its options; where both bind a key, FROM's binding wins."
  (dolist (key (orrery.model:keymap-keys (symbol-value from)))
    (bind key (orrery.model:keymap-lookup (symbol-value from) key) :keymap into)))

(defun bind-arrows (prefixes family &key (keymap '*root-keymap*))
  "Bind each arrow, after each of PREFIXES, to FAMILY's command for that side:
\"split\" gives split-left, split-down, split-up and split-right."
  (dolist (side '("Left" "Down" "Up" "Right"))
    (bind (mapcar (lambda (prefix) (concatenate 'string prefix side)) prefixes)
          (intern (format nil "~:@(~a-~a~)" family side) '#:orrery-user)
          :keymap keymap)))
