;;; src/packages.lisp
;;; ABOUTME: Package definitions for Chatterbox IRC MCP Server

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
        #:cl-mcp.conditions
        #:chatterbox.session
        #:chatterbox.irc)
  (:shadowing-import-from #:cl-mcp.conditions #:parse-error)
  (:export
   #:register-irc-tools))

(defpackage #:chatterbox
  (:use #:cl
        #:chatterbox.session
        #:chatterbox.tools)
  (:import-from #:cl-mcp
                #:make-server
                #:run-server)
  (:export
   #:start))
