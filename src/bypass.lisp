(defpackage #:shun/bypass
  (:use #:cl)
  (:export #:*bypass*))
(in-package #:shun/bypass)

(defvar *bypass* nil
  "When true, every fetcher runs its body on each call and stores nothing, and
*MW-SHUN* passes every request through untouched.")
