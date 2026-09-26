(defsystem "shun"
  :version "0.1.0"
  :description "On-demand revalidation for web apps: tagged data caches, per-path versions and a version-stamped ETag middleware for Lack"
  :author "Akira Tempaku"
  :maintainer "Akira Tempaku <paku@skyizwhite.dev>"
  :license "MIT"
  :homepage "https://github.com/skyizwhite/shun"
  :source-control (:git "https://github.com/skyizwhite/shun.git")
  :class :package-inferred-system
  :pathname "src"
  :depends-on ("shun/main")
  :in-order-to ((test-op (test-op "shun-test"))))
