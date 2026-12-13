(defsystem "shun-test"
  :version "0.2.0"
  :class :package-inferred-system
  :pathname "tests"
  :depends-on ("rove"
               "shun-test/fetcher"
               "shun-test/path"
               "shun-test/etag")
  :perform (test-op (o c) (symbol-call :rove :run c :style :dot)))
