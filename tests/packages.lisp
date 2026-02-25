;;; tests/packages.lisp
;;; ABOUTME: Test package definitions for Chatterbox

(defpackage #:chatterbox/tests
  (:use #:cl #:fiveam
        #:chatterbox.session
        #:chatterbox.irc
        #:chatterbox.tools)
  (:import-from #:cl-mcp.conditions
                #:invalid-params
                #:method-not-found)
  (:export #:chatterbox-tests))
