(defpackage #:shun/fetcher
  (:use #:cl)
  (:import-from #:function-cache
                #:defcached
                #:clear-cache
                #:find-function-cache-for-name
                #:hash-table-function-cache
                #:get-cached-value)
  (:export #:*bypass*
           #:deffetcher
           #:revalidate-tag))
(in-package #:shun/fetcher)

(defvar *bypass* nil
  "When true, every fetcher runs its body on each call and stores nothing.")

(defclass fetcher-cache (hash-table-function-cache) ())

(defmethod get-cached-value ((cache fetcher-cache) key)
  (if *bypass*
      (values nil nil)
      (call-next-method)))

(defmethod (setf get-cached-value) (new (cache fetcher-cache) key)
  (if *bypass*
      new
      (call-next-method)))

(defvar *tagged-fetchers* (make-hash-table :test #'equal)
  "Tag string -> the names of the fetchers it clears.")

(defmacro deffetcher (name lambda-list tags &body body)
  "Define NAME as a memoized function (see FUNCTION-CACHE:DEFCACHED) and register
it under each of TAGS, a literal list of strings, for REVALIDATE-TAG."
  `(progn
     (defcached (,name :cache-class fetcher-cache) ,lambda-list ,@body)
     (dolist (tag ',tags)
       (pushnew ',name (gethash tag *tagged-fetchers*)))
     ',name))

(defun revalidate-tag (tag)
  "Clear the cache of every fetcher defined with TAG. Signals an error for a tag
no fetcher carries. Returns TAG."
  (multiple-value-bind (names found) (gethash tag *tagged-fetchers*)
    (unless found
      (error "No fetcher is tagged ~s" tag))
    (dolist (name names)
      (clear-cache (find-function-cache-for-name name)))
    tag))
