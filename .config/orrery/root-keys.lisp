;;;; Root key help (orrery IDE-038), a prototype: every key bound at root, in
;;;; columns, under the headings in bindings.lisp. It reads *ROOT-KEYMAP* itself,
;;;; so it shows what is bound now; a key bound without a heading, by BIND or by
;;;; orrery's defaults, is under "Other". noctalia draws it: ./noctalia/keys,
;;;; panel `root`. Loaded by init.lisp, whose SHOW-KEY-HELP opens and closes it
;;;; with the mode below.
;;;;
;;;; Gaps it marks: a keymap has no place for a heading, and the panel reads a
;;;; keymap through this file, not a query.
(in-package #:orrery)

(defvar *keymap-headings* '()
  "For each keymap DEFINE-HEADED-KEYMAP defined, (HEADING KEY...) lists: a plist.")

(defun headed-keys (rows)
  "ROWS' keys, parsed, under the string that comes before them: (HEADING KEY...)
lists. Keys before the first string are left out."
  (let ((groups '()))
    (dolist (row rows)
      (if (stringp row)
          (push (list row) groups)
          (when groups
            (dolist (key (butlast row))
              (push (parse-key key) (rest (first groups)))))))
    (loop for (heading . keys) in (nreverse groups)
          collect (cons heading (reverse keys)))))

(defmacro define-headed-keymap (name &body rows)
  "DEFKEYMAP, where a string between ROWS is the heading of the rows after it."
  `(progn
     (setf (getf *keymap-headings* ',name) (headed-keys ',rows))
     (defkeymap ,name ,@(remove-if #'stringp rows))))

;;; Keys as the panel writes them

(defparameter *key-signs*
  '(("Left" . "←") ("Right" . "→") ("Up" . "↑") ("Down" . "↓")
    ("Next" . "PgDn") ("Prior" . "PgUp")
    ("grave" . "`") ("slash" . "/") ("backslash" . "\\") ("period" . ".")
    ("WheelLeft" . "Wheel←") ("WheelRight" . "Wheel→")
    ("WheelUp" . "Wheel↑") ("WheelDown" . "Wheel↓")
    ("comma" . ",") ("apostrophe" . "'") ("semicolon" . ";"))
  "Key names the panel writes as a sign.")

(defun key-sign (name)
  "NAME, a key's name without modifiers, as the panel writes it."
  (cond ((cdr (assoc name *key-signs* :test #'string=)))
        ((uiop:string-prefix-p "XF86" name) (subseq name 4))
        (t name)))

(defun key-parts (key)
  "KEY's modifiers, such as \"Super+Shift+\", and its sign."
  (let* ((string (key-string key))
         (start (1+ (or (position #\+ string :from-end t :end (1- (length string))) -1))))
    (values (subseq string 0 start) (key-sign (subseq string start)))))

(defun signs-label (signs)
  "SIGNS side by side, a run of three or more digits as its ends."
  (if (and (< 2 (length signs))
           (loop for (a b) on signs
                 always (and (= 1 (length a)) (digit-char-p (char a 0))
                             (or (null b) (string= b (code-char (1+ (char-code (char a 0)))))))))
      (format nil "~a–~a" (first signs) (first (last signs)))
      (format nil "~{~a~^ ~}" signs)))

(defun key-labels (keys)
  "One label for KEYS that share modifiers: \"Super+← → ↑ ↓\", \"Super+1–9\"."
  (let ((groups '()))
    (dolist (key keys (loop for (modifiers . signs) in (nreverse groups)
                            collect (concatenate 'string modifiers
                                                 (signs-label (reverse signs)))))
      (multiple-value-bind (modifiers sign) (key-parts key)
        (let ((group (assoc modifiers groups :test #'string=)))
          (if group
              (push sign (rest group))
              (push (list modifiers sign) groups)))))))

;;; Rows: the binds of one command family share one

(defun target-family (target)
  "The name TARGET shares with the binds that differ from it only in a side or a
number: \"focus\" for FOCUS-LEFT, \"switch-context N\" for (SWITCH-CONTEXT 1). NIL
when it has none."
  (multiple-value-bind (command arguments) (target-call target)
    (let ((name (and (symbolp command) (string-downcase command)))
          (argument (first (last arguments))))
      (cond ((null name) nil)
            ((integerp argument) (format nil "~a N" name))
            ((member argument '(:left :right :top :bottom)) name)
            (arguments nil)
            (t (dolist (side '("-left" "-right" "-up" "-down"))
                 (when (uiop:string-suffix-p name side)
                   (return (subseq name 0 (- (length name) (length side)))))))))))

(defun help-rows (keymap keys)
  "The panel's rows for KEYS of KEYMAP: (COMMAND . KEYS) in the order first bound.
A family with one target bound goes by that target's own name."
  (let ((rows '()))
    (dolist (key keys)
      (let* ((target (keymap-lookup keymap key))
             (name (or (key-help-name target) "λ"))
             (family (or (target-family target) name))
             (row (assoc family rows :test #'string=)))
        (if row
            (progn (pushnew name (second row) :test #'string=)
                   (push key (cddr row)))
            (push (list* family (list name) (list key)) rows))))
    (loop for (family names . keys) in (nreverse rows)
          collect (cons (if (rest names) family (first names)) (reverse keys)))))

(defun help-groups (name)
  "(HEADING ROW...) for each heading of the keymap variable NAME that has a key
bound now, then \"Other\" for the keys with no heading."
  (let* ((keymap (symbol-value name))
         (headings (getf *keymap-headings* name))
         (headed (mapcan (lambda (group) (copy-list (rest group))) headings)))
    (loop for (heading . keys)
            in (append headings
                       (list (cons "Other" (remove-if (lambda (key)
                                                        (member key headed :test #'equalp))
                                                      (keymap-keys keymap)))))
          for bound = (remove-if-not (lambda (key) (keymap-lookup keymap key)) keys)
          when bound collect (cons heading (help-rows keymap bound)))))

(defun help-groups-json (name)
  "HELP-GROUPS of NAME as the panel's JSON."
  (com.inuoe.jzon:stringify
   (map 'vector
        (lambda (group)
          (orrery.model::json-object
           "heading" (first group)
           "rows" (map 'vector
                       (lambda (row)
                         (orrery.model::json-object
                          "command" (car row)
                          "keys" (coerce (key-labels (cdr row)) 'vector)))
                       (rest group))))
        (help-groups name))))

;; The mode the help is up in. It binds nothing and is one-shot, so the next key,
;; whatever it is, closes the help and does nothing else. (noctalia gives a panel
;; only the keys it lists, and none with Super.)
(defkeymap (root-keys-mode))
