;;; src/packages.lisp
;;; ABOUTME: Package definitions for Chatterbox IRC MCP Server

(defpackage #:chatterbox.conditions
  (:use #:cl)
  (:shadow #:parse-error)
  (:export
   ;; Condition types
   #:mcp-error
   #:json-rpc-error
   #:parse-error
   #:invalid-request
   #:method-not-found
   #:invalid-params
   #:internal-error
   ;; Condition accessors
   #:error-code
   #:error-message
   #:error-data))

(defpackage #:chatterbox.json-rpc
  (:use #:cl #:chatterbox.conditions)
  (:shadowing-import-from #:chatterbox.conditions #:parse-error)
  (:export
   ;; Message types
   #:json-rpc-request
   #:json-rpc-response
   ;; Accessors
   #:request-id
   #:request-method
   #:request-params
   #:response-id
   #:response-result
   #:response-error
   ;; Constructors
   #:make-request
   #:make-notification
   #:notification-p
   #:make-success-response
   #:make-error-response
   ;; Functions
   #:parse-message
   #:encode-response
   #:encode-error
   #:convert-for-json))

(defpackage #:chatterbox.transport
  (:use #:cl #:chatterbox.json-rpc)
  (:export
   #:read-message
   #:write-message
   #:with-stdio-transport))

(defpackage #:chatterbox.session
  (:use #:cl)
  (:export
   #:*session*
   #:irc-session
   #:make-irc-session
   #:session-connection
   #:session-thread
   #:session-messages
   #:session-message-lock
   #:session-max-messages
   #:session-connected-p
   ;; Message entry
   #:message-entry
   #:make-message-entry
   #:entry-timestamp
   #:entry-channel
   #:entry-nick
   #:entry-type
   #:entry-content
   ;; Operations
   #:buffer-message
   #:read-messages
   #:clear-messages
   #:buffer-size))

(defpackage #:chatterbox.irc
  (:use #:cl #:chatterbox.session)
  (:export
   #:irc-connect
   #:irc-disconnect
   #:irc-join
   #:irc-part
   #:irc-send
   #:irc-read
   #:irc-who
   #:irc-status))

(defpackage #:chatterbox.tools
  (:use #:cl
        #:chatterbox.conditions
        #:chatterbox.session
        #:chatterbox.irc)
  (:shadowing-import-from #:chatterbox.conditions #:parse-error)
  (:export
   #:*tools*
   #:tool-definition
   #:tool-name
   #:tool-description
   #:tool-input-schema
   #:tool-handler
   #:register-tool
   #:get-tool
   #:list-tools
   #:tools-for-mcp
   #:call-tool
   #:validate-tool-args))

(defpackage #:chatterbox
  (:use #:cl
        #:chatterbox.conditions
        #:chatterbox.json-rpc
        #:chatterbox.transport
        #:chatterbox.session
        #:chatterbox.tools)
  (:shadowing-import-from #:chatterbox.conditions #:parse-error)
  (:export
   #:start
   #:run-server
   #:*server-info*))
