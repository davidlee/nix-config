;;; orrery-dired.el --- Release Orrery's Dired frame role -*- lexical-binding: t; -*-

(require 'seq)

(defun orrery-dired--showing-root-p (frame root)
  "Return non-nil when FRAME shows Dired at or below ROOT in its active tab."
  (seq-some
   (lambda (window)
     (with-current-buffer (window-buffer window)
       (and (derived-mode-p 'dired-mode)
            (string-prefix-p root (file-name-as-directory
                                   (expand-file-name default-directory))))))
   (window-list frame 'no-minibuffer)))

(defun orrery-dired--release-role (frame)
  "Clear FRAME's Dired role once it stops showing the launch directory."
  (when-let* ((role (frame-parameter frame 'orrery-dired-role))
              ((not (frame-parameter frame 'orrery-dired-releasing)))
              ((not (orrery-dired--showing-root-p frame (cdr role)))))
    (let ((default-directory "/")
          (process-environment
           (seq-remove (lambda (entry) (string-prefix-p "LD_LIBRARY_PATH=" entry))
                       process-environment)))
      (condition-case err
          (progn
            (make-process
             :name "orrery-release-dired" :noquery t
             :command (list "orrery" "set-window-attributes"
                            (concat "emacs/frame=" (car role)) "{\"emacs/role\":null}")
             :sentinel
             (lambda (process _event)
               (when (and (frame-live-p frame)
                          (memq (process-status process) '(exit signal failed)))
                 (set-frame-parameter frame 'orrery-dired-releasing nil)
                 (if (= (process-exit-status process) 0)
                     (set-frame-parameter frame 'orrery-dired-role nil)
                   (message "Orrery could not clear Dired role for %s" (car role))))))
            (set-frame-parameter frame 'orrery-dired-releasing t))
        (file-error (message "Orrery could not clear Dired role: %s"
                             (error-message-string err)))))))

(defun orrery-dired-open (id)
  "Open Dired in the selected frame and associate it with Orrery frame ID."
  (let ((root (file-name-as-directory (expand-file-name default-directory)))
        (frame (selected-frame)))
    (unwind-protect
        (dired root)
      (set-frame-parameter frame 'orrery-dired-role (cons id root)))))

(add-hook 'window-buffer-change-functions #'orrery-dired--release-role)

(provide 'orrery-dired)
;;; orrery-dired.el ends here
