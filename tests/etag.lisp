(defpackage #:shun-test/etag
  (:use #:cl
        #:rove)
  (:import-from #:shun/bypass
                #:*bypass*)
  (:import-from #:shun/path
                #:*page-versions*
                #:revalidate-path)
  (:import-from #:shun/etag
                #:*swr-cache-control*
                #:shun-middleware
                #:current-etag
                #:renew-build-id
                #:opaque-tag
                #:if-none-match-p
                #:taggable-request-p
                #:opted-in-p))
(in-package #:shun-test/etag)

(defun make-env (&key (method :get) (path "/") query if-none-match)
  (let ((headers (make-hash-table :test #'equal)))
    (when if-none-match
      (setf (gethash "if-none-match" headers) if-none-match))
    (list :request-method method
          :path-info path
          :query-string query
          :headers headers)))

(defun swr-response (&rest extra-headers)
  (list 200
        (append (list :content-type "text/html" :cache-control *swr-cache-control*)
                extra-headers)
        (list "body")))

(defun swr-app (&optional counter)
  (lambda (env)
    (declare (ignore env))
    (when counter (funcall counter))
    (swr-response)))

(deftest current-etag
  (let ((*page-versions* (make-hash-table :test #'equal)))
    (testing "is a weak tag shared by paths at the same version"
      (ok (uiop:string-prefix-p "W/\"" (current-etag "/")))
      (ok (string= (current-etag "/") (current-etag "/about"))))
    (testing "changes only for the revalidated path"
      (let ((root (current-etag "/"))
            (about (current-etag "/about")))
        (revalidate-path "/about")
        (ok (string= root (current-etag "/")))
        (ok (string/= about (current-etag "/about")))))
    (testing "passes everything through while bypassed"
    (let ((app (funcall (shun-middleware) (swr-app)))
          (*bypass* t))
      (ok (null (getf (second (funcall app (make-env))) :etag)))
      (ok (= 200 (first (funcall app (make-env :if-none-match (current-etag "/"))))))))
  (testing "takes another version function"
      (ok (string/= (current-etag "/")
                    (current-etag "/" :version (lambda (path)
                                                 (declare (ignore path))
                                                 99)))))))

(deftest renew-build-id
  (testing "never repeats a build id"
    (let ((before (current-etag "/")))
      (renew-build-id)
      (let ((once (current-etag "/")))
        (renew-build-id)
        (ok (string/= before once))
        (ok (string/= once (current-etag "/")))))))

(deftest opaque-tag
  (testing "strips the weak prefix and surrounding whitespace"
    (ok (string= "\"a.1\"" (opaque-tag "W/\"a.1\"")))
    (ok (string= "\"a.1\"" (opaque-tag "\"a.1\"")))
    (ok (string= "\"a.1\"" (opaque-tag (format nil " ~cW/\"a.1\" " #\Tab))))))

(deftest if-none-match-p
  (let ((etag "W/\"b.3\""))
    (testing "matches the exact tag"
      (ok (if-none-match-p (make-env :if-none-match etag) etag)))
    (testing "compares weakly"
      (ok (if-none-match-p (make-env :if-none-match "\"b.3\"") etag)))
    (testing "matches any tag in a list"
      (ok (if-none-match-p (make-env :if-none-match "W/\"x\", W/\"b.3\"") etag))
      (ok (if-none-match-p (make-env :if-none-match (format nil "W/\"x\",~cW/\"b.3\"" #\Tab)) etag)))
    (testing "rejects other tags, the wildcard and a missing header"
      (ok (not (if-none-match-p (make-env :if-none-match "W/\"b.2\"") etag)))
      (ok (not (if-none-match-p (make-env :if-none-match "*") etag)))
      (ok (not (if-none-match-p (make-env) etag))))))

(deftest taggable-request-p
  (testing "accepts plain GET and HEAD page requests"
    (ok (taggable-request-p (make-env)))
    (ok (taggable-request-p (make-env :method :head :path "/blog/x"))))
  (testing "rejects other methods and query strings"
    (ok (not (taggable-request-p (make-env :method :post))))
    (ok (not (taggable-request-p (make-env :query "draft-key=a"))))))

(deftest opted-in-p
  (testing "accepts a 200 that carries the configured Cache-Control"
    (ok (opted-in-p (swr-response) *swr-cache-control*)))
  (testing "rejects other statuses, other cache policies and per-visitor responses"
    (ok (not (opted-in-p (list 404 (list :cache-control *swr-cache-control*) nil) *swr-cache-control*)))
    (ok (not (opted-in-p (list 200 (list :cache-control "private, no-store") nil) *swr-cache-control*)))
    (ok (not (opted-in-p (list 200 (list :content-type "text/html") nil) *swr-cache-control*)))
    (ok (not (opted-in-p (swr-response :set-cookie "a=b") *swr-cache-control*)))))

(deftest shun-middleware
  (let* ((*page-versions* (make-hash-table :test #'equal))
         (calls 0)
         (app (funcall (shun-middleware) (swr-app (lambda () (incf calls)))))
         (etag (current-etag "/")))
    (testing "tags a fresh response"
      (let ((res (funcall app (make-env))))
        (ok (= 200 (first res)))
        (ok (string= etag (getf (second res) :etag)))
        (ok (string= *swr-cache-control* (getf (second res) :cache-control)))))
    (testing "answers a matching If-None-Match with 304 without running the app"
      (let ((before calls)
            (res (funcall app (make-env :if-none-match etag))))
        (ok (= 304 (first res)))
        (ok (= before calls))
        (ok (string= etag (getf (second res) :etag)))
        (ok (string= *swr-cache-control* (getf (second res) :cache-control)))
        (ok (null (third res)))))
    (testing "renders again for a stale tag"
      (ok (= 200 (first (funcall app (make-env :if-none-match "W/\"0.0\""))))))
    (testing "invalidates only the revalidated path"
      (revalidate-path "/")
      (ok (= 200 (first (funcall app (make-env :if-none-match etag)))))
      (ok (= 304 (first (funcall app (make-env :if-none-match (current-etag "/"))))))
      (ok (= 304 (first (funcall app (make-env :path "/about" :if-none-match etag))))))
    (testing "invalidates every path on a new build id"
      (let ((about (current-etag "/about")))
        (renew-build-id)
        (ok (= 200 (first (funcall app (make-env :path "/about" :if-none-match about)))))))
    (testing "leaves a request with a query string untouched"
      (ok (null (getf (second (funcall app (make-env :query "x=1"))) :etag)))))
  (testing "leaves a response that did not opt in untouched"
    (let ((app (funcall (shun-middleware)
                        (lambda (env)
                          (declare (ignore env))
                          (list 200 (list :cache-control "private, no-store") (list "body"))))))
      (ok (null (getf (second (funcall app (make-env))) :etag)))))
  (testing "tags a delayed response"
    (let* ((app (funcall (shun-middleware)
                         (lambda (env)
                           (declare (ignore env))
                           (lambda (responder) (funcall responder (swr-response))))))
           (result nil))
      (funcall (funcall app (make-env)) (lambda (res) (setf result res)))
      (ok (string= (current-etag "/") (getf (second result) :etag)))))
  (testing "takes another Cache-Control as the opt-in and the 304's header"
    (let* ((*page-versions* (make-hash-table :test #'equal))
           (public "public, max-age=60")
           (app (funcall (shun-middleware :cache-control public)
                         (lambda (env)
                           (declare (ignore env))
                           (list 200 (list :cache-control public) (list "body"))))))
      (ok (string= (current-etag "/") (getf (second (funcall app (make-env))) :etag)))
      (let ((res (funcall app (make-env :if-none-match (current-etag "/")))))
        (ok (= 304 (first res)))
        (ok (string= public (getf (second res) :cache-control))))))
  (testing "takes another opt-in predicate"
    (let ((app (funcall (shun-middleware :taggable-p (lambda (res) (= 200 (first res))))
                        (lambda (env)
                          (declare (ignore env))
                          (list 200 (list :content-type "text/html") (list "body"))))))
      (ok (string= (current-etag "/") (getf (second (funcall app (make-env))) :etag)))))
  (testing "takes another version function"
    (let* ((*page-versions* (make-hash-table :test #'equal))
           (version (lambda (path) (length path)))
           (app (funcall (shun-middleware :version version) (swr-app))))
      (ok (= 304 (first (funcall app (make-env :path "/about"
                                               :if-none-match (current-etag "/xxxxx" :version version))))))
      (ok (= 200 (first (funcall app (make-env :path "/about"
                                               :if-none-match (current-etag "/")))))))))
