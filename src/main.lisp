(uiop:define-package :shun
  (:nicknames #:shun/main)
  (:use #:cl)
  (:use-reexport #:shun/fetcher
                 #:shun/path
                 #:shun/etag))
(in-package :shun)
