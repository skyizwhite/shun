(defpackage #:shun-test/path
  (:use #:cl
        #:rove)
  (:import-from #:shun/path
                #:*page-versions*
                #:page-version
                #:revalidate-path))
(in-package #:shun-test/path)

(deftest revalidate-path
  (let ((*page-versions* (make-hash-table :test #'equal)))
    (testing "unvisited paths start at version 0"
      (ok (= 0 (page-version "/blog"))))
    (testing "increments only the given path"
      (ok (string= "/blog" (revalidate-path "/blog")))
      (revalidate-path "/blog")
      (ok (= 2 (page-version "/blog")))
      (ok (= 0 (page-version "/"))))))
