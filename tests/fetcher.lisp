(defpackage #:shun-test/fetcher
  (:use #:cl
        #:rove)
  (:import-from #:shun/bypass
                #:*bypass*)
  (:import-from #:shun/fetcher
                #:deffetcher
                #:revalidate-tag))
(in-package #:shun-test/fetcher)

(defvar *alpha-calls* 0)
(defvar *beta-calls* 0)
(defvar *gamma-calls* 0)

(deffetcher fetch-alpha (x) ("alpha" "shared")
  (incf *alpha-calls*)
  (* x 10))

(deffetcher fetch-beta () ("beta" "shared")
  (incf *beta-calls*)
  :beta)

(defun reset-fetchers ()
  (revalidate-tag "shared")
  (setf *alpha-calls* 0
        *beta-calls* 0))

(deftest deffetcher
  (testing "memoizes like defcached"
    (reset-fetchers)
    (ok (= 10 (fetch-alpha 1)))
    (ok (= 10 (fetch-alpha 1)))
    (ok (= 1 *alpha-calls*)))
  (testing "returns the name"
    (ok (eq 'fetch-gamma
            (eval '(deffetcher fetch-gamma () ("gamma") :gamma)))))
  (testing "stays revalidatable after a redefinition"
    (eval '(deffetcher fetch-gamma () ("gamma") (incf *gamma-calls*) :gamma))
    (eval '(deffetcher fetch-gamma () ("gamma") (incf *gamma-calls*) :gamma))
    (setf *gamma-calls* 0)
    (fetch-gamma)
    (revalidate-tag "gamma")
    (fetch-gamma)
    (ok (= 2 *gamma-calls*))))

(deftest bypass
  (testing "every call runs the body and nothing is kept"
    (reset-fetchers)
    (let ((*bypass* t))
      (ok (= 10 (fetch-alpha 1)))
      (ok (= 10 (fetch-alpha 1)))
      (ok (= 2 *alpha-calls*)))
    (fetch-alpha 1)
    (ok (= 3 *alpha-calls*)))
  (testing "results are kept again once it is off"
    (fetch-alpha 1)
    (ok (= 3 *alpha-calls*))))

(deftest revalidate-tag
  (testing "clears every fetcher carrying the tag and nothing else"
    (reset-fetchers)
    (fetch-alpha 1)
    (fetch-beta)
    (ok (string= "alpha" (revalidate-tag "alpha")))
    (fetch-alpha 1)
    (fetch-beta)
    (ok (= 2 *alpha-calls*))
    (ok (= 1 *beta-calls*)))
  (testing "a tag shared by several fetchers clears all of them"
    (reset-fetchers)
    (fetch-alpha 1)
    (fetch-beta)
    (revalidate-tag "shared")
    (fetch-alpha 1)
    (fetch-beta)
    (ok (= 2 *alpha-calls*))
    (ok (= 2 *beta-calls*)))
  (testing "an unknown tag is a programming error"
    (ok (signals (revalidate-tag "nope") 'error))))
