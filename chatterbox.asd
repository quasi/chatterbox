(asdf:defsystem #:chatterbox
  :description "IRC MCP Server — exposes IRC operations as MCP tools for agent communication"
  :author "Abhijit Rao <quasi@quasilabs.com>"
  :license "MIT"
  :version "0.1.0"
  :depends-on (#:birch
               #:yason
               #:bordeaux-threads
               #:alexandria
               #:local-time)
  :serial t
  :components ((:module "src"
                :serial t
                :components ((:file "packages")
                             (:file "conditions")
                             (:file "json-rpc")
                             (:file "transport")
                             (:file "session")
                             (:file "irc")
                             (:file "tools")
                             (:file "server")))))

(asdf:defsystem #:chatterbox/tests
  :description "Tests for Chatterbox"
  :depends-on (#:chatterbox
               #:fiveam)
  :serial t
  :components ((:module "tests"
                :serial t
                :components ((:file "packages")
                             (:file "session-tests")
                             (:file "tools-tests")
                             (:file "integration-tests"))))
  :perform (asdf:test-op (o c)
             (uiop:symbol-call :fiveam :run!
                               (uiop:find-symbol* :chatterbox-tests
                                                   :chatterbox/tests))))
