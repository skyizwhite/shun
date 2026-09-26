(defpackage #:shun/path
  (:use #:cl)
  (:export #:page-version
           #:revalidate-path))
(in-package #:shun/path)

(defvar *page-versions* (make-hash-table :test #'equal #+sbcl :synchronized #+sbcl t)
  "Path -> how many times it has been revalidated.")

(defun page-version (path)
  "The current version of PATH, 0 until it is first revalidated."
  (gethash path *page-versions* 0))

(defun revalidate-path (path)
  "Bump the version of PATH so the ETags issued for it so far no longer match.
Returns PATH."
  (incf (gethash path *page-versions* 0))
  path)
