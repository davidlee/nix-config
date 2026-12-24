(in-package #:orrery-user)

(defcommand pick-desktop ()
  "Switch to a desktop window or Emacs buffer. Tab offers other placements."
  (call-in-wm #'leave-keymap)
  (let ((picker (config-script "desktop-picker")))
    (open-picker "Windows and buffers" (list picker)
                 :actions (list picker "actions") :action (list picker "act"))))

(defcommand open-desktop-buffer ((buffer-id string))
  "Show a live picker buffer in a fresh tagged Emacs frame here."
  ;; Only the adapter's opaque ASCII buffer ID crosses into an Elisp form.
  (unless (and (plusp (length buffer-id))
               (every (lambda (c) (or (alphanumericp c) (char= c #\-))) buffer-id))
    (refuse "Invalid buffer ID"))
  (let* ((token (orrery.model:nanoid :size 20))
         (form (format nil "(orrery-switch-open ~S ~S)" buffer-id token)))
    (spawn (emacs-frame-running form (current-working-directory))
           :attributes (list (cons "emacs-frame" token)) :app-id "emacs")))

(defcommand pick-firefox-tab ()
  "Search live Firefox tabs across windows and visit the chosen tab."
  (call-in-wm #'leave-keymap)
  (let ((tabs (config-script "firefox-tabs")))
    (open-picker "Firefox tabs" (list tabs) :action (list tabs))))

(defcommand pick-firefox-history ()
  "Search Firefox history. Shift+Enter always opens a new window."
  (call-in-wm #'leave-keymap)
  (let ((history (config-script "firefox-tabs")))
    (open-picker "Firefox history" (list history "search")
                 :query-source t :action (list history "visit")
                 :alternate (list history "new-window"))))
