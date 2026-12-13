(defpackage #:shun/etag
  (:use #:cl)
  (:import-from #:lack/util
                #:funcall-with-cb)
  (:import-from #:shun/bypass
                #:*bypass*)
  (:import-from #:shun/path
                #:page-version)
  (:export #:*swr-cache-control*
           #:shun-middleware
           #:current-etag
           #:renew-build-id))
(in-package #:shun/etag)

(defparameter *swr-cache-control*
  "public, max-age=0, stale-while-revalidate=604800, stale-if-error=604800"
  "Cache-Control under which a page opts into the version-stamped ETag by default.")

(defvar *build-id* (get-universal-time))

(defun renew-build-id ()
  "Start a new build id, which invalidates every ETag issued so far. Runs on its
own when an image dumped with UIOP starts."
  (setf *build-id* (max (get-universal-time) (1+ *build-id*))))

(uiop:register-image-restore-hook 'renew-build-id nil)

(defun current-etag (path &key (version #'page-version))
  "The weak ETag PATH currently carries: the build id and the path's version."
  (format nil "W/\"~a.~a\"" *build-id* (funcall version path)))

(defun taggable-request-p (env)
  (and (member (getf env :request-method) '(:get :head))
       (uiop:emptyp (getf env :query-string))))

(defun opted-in-p (res cache-control)
  (destructuring-bind (status headers &rest body) res
    (declare (ignore body))
    (and (= status 200)
         (equal (getf headers :cache-control) cache-control)
         (null (getf headers :set-cookie)))))

(defun opaque-tag (etag)
  (let ((etag (string-trim '(#\Space #\Tab) etag)))
    (if (uiop:string-prefix-p "W/" etag)
        (subseq etag 2)
        etag)))

(defun if-none-match-p (env etag)
  (let ((header (gethash "if-none-match" (getf env :headers))))
    (and header
         (member (opaque-tag etag)
                 (mapcar #'opaque-tag (uiop:split-string header :separator ","))
                 :test #'string=))))

(defun tag-response (res etag)
  (destructuring-bind (status headers &rest body) res
    (let ((headers (copy-list headers)))
      (setf (getf headers :etag) etag)
      (list* status headers body))))

(defun shun-middleware (&key (version #'page-version)
                          (cache-control *swr-cache-control*)
                          (taggable-p (lambda (res) (opted-in-p res cache-control))))
  "Return a Lack middleware that stamps a GET or HEAD page response with an ETag
made of the build id and the path's version, and answers a matching
If-None-Match with 304 before the app runs. A request with a query string is
never tagged, and nothing is while *BYPASS* is true.
Options: :VERSION (function of a path returning its version, PAGE-VERSION by
default), :CACHE-CONTROL (the header a 304 carries and, by default, the one a
200 must carry to be tagged), :TAGGABLE-P (function of a response deciding
whether it gets an ETag)."
  (lambda (app)
    (lambda (env)
      (if (or *bypass* (not (taggable-request-p env)))
          (funcall app env)
          (let ((etag (current-etag (getf env :path-info) :version version)))
            (if (if-none-match-p env etag)
                `(304 (:etag ,etag :cache-control ,cache-control) ())
                (funcall-with-cb
                 app env
                 (lambda (res)
                   (if (funcall taggable-p res)
                       (tag-response res etag)
                       res)))))))))
