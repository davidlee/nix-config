(in-package #:orrery-user)

;;;; Local project declarations. Publish a fresh registry only after the file
;;;; loads and its JSON export succeeds; readers keep the previous list on error.
(defstruct project id name root active)
(defvar *projects* nil)
(defvar *project-registry-file* (merge-pathnames "projects.local.lisp" *load-pathname*))
(defvar *project-export-file*
  (merge-pathnames "orrery/projects.json" (uiop:xdg-cache-home)))

(defun project-directory (path)
  "An absolute, lexically normalised directory name, even if it does not exist."
  (let* ((text (namestring (pathname path)))
         (absolute (merge-pathnames (if (uiop:string-prefix-p "~/" text)
                                        (subseq text 2) text)
                                    (user-homedir-pathname)))
         (directory (pathname-directory (uiop:ensure-directory-pathname absolute)))
         (parts nil))
    (dolist (part (rest directory))
      (cond ((member part '(:up :back)) (pop parts))
            ((equal part "."))
            (t (push part parts))))
    (let ((name (namestring (make-pathname :directory (cons :absolute (nreverse parts))))))
      (if (equal name "/") name (string-right-trim "/" name)))))

(defun list-projects () (copy-list *projects*))
(defun active-projects () (remove-if-not #'project-active *projects*))
(defun find-project (id) (find id *projects* :key #'project-id :test #'equal))

(defun define-project (id &key (name id) root (active t))
  "Declare a project. IDs are unique and suitable for the line-based picker."
  (check-type id string)
  (check-type name string)
  (unless (and (plusp (length id)) (every (lambda (c) (<= 32 (char-code c))) id)
               (not (find #\Rubout id)))
    (error "Invalid project ID: ~S" id))
  (when (find-project id) (error "Duplicate project ID: ~S" id))
  (let ((project (make-project :id id :name name :root (and root (project-directory root))
                               :active (not (null active)))))
    (setf *projects* (append *projects* (list project)))
    project))

(defun project-for-path (pathname)
  "Find the most specific declared root containing PATHNAME, including inactive projects."
  (let ((path (project-directory pathname)) (best nil))
    (dolist (project *projects* best)
      (let ((root (project-root project)))
        (when (and root (or (equal root path)
                            (uiop:string-prefix-p (if (equal root "/") root
                                                      (concatenate 'string root "/")) path))
                   (or (null best) (> (length root) (length (project-root best)))))
          (setf best project))))))

(defun project-json-object (&rest fields)
  (let ((object (make-hash-table :test #'equal)))
    (loop for (key value) on fields by #'cddr do (setf (gethash key object) value))
    object))

(defun export-projects (&optional (path *project-export-file*))
  "Atomically replace the JSON snapshot with all declared projects."
  (let ((path (merge-pathnames path)))
    (ensure-directories-exist path)
    (uiop:with-temporary-file (:stream out :pathname temp :directory (uiop:pathname-directory-pathname path)
                              :keep t)
      (unwind-protect
           (progn
             (write-line
              (com.inuoe.jzon:stringify
               (project-json-object "version" 1 "projects"
                 (map 'vector (lambda (project)
                                (project-json-object "id" (project-id project)
                                  "name" (project-name project)
                                  "root" (or (project-root project) 'null)
                                  "active" (project-active project)))
                      *projects*))) out)
             (close out)
             (uiop:rename-file-overwriting-target temp path))
        (when (probe-file temp) (delete-file temp))))
    path))

(defun reload-projects (&optional (file *project-registry-file*))
  "Replace the declarations from FILE and refresh the JSON export. Missing FILE means empty."
  (setf *projects*
        (let ((*projects* nil)
              (*package* (find-package '#:orrery-user)))
          (when (probe-file file) (load file))
          (export-projects)
          *projects*)))
