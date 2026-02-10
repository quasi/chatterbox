;;; tests/packages.lisp
;;; ABOUTME: Test package definitions for Chatterbox

(defpackage #:chatterbox/tests
  (:use #:cl #:fiveam
        #:chatterbox.session
        #:chatterbox.irc
        #:chatterbox.tools)
  (:import-from #:chatterbox.json-rpc
                #:parse-message
                #:encode-response
                #:make-success-response
                #:make-error-response
                #:request-id
                #:request-method
                #:request-params
                #:response-id
                #:response-result
                #:response-error
                #:convert-for-json)
  (:import-from #:chatterbox.transport
                #:read-message
                #:write-message
                #:with-stdio-transport)
  (:import-from #:chatterbox.conditions
                #:mcp-error
                #:json-rpc-error
                #:invalid-request
                #:method-not-found
                #:invalid-params
                #:error-code
                #:error-message)
  (:export #:chatterbox-tests))
