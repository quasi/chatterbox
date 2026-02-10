;;; src/tools.lisp
;;; ABOUTME: MCP tool definitions and dispatch for IRC operations

(in-package #:chatterbox.tools)

;;; Tool Definition Structure

(defstruct (tool-definition (:conc-name tool-))
  "Definition of an MCP tool"
  (name "" :type string)
  (description "" :type string)
  (input-schema nil :type list)
  (handler nil :type (or function null)))

;;; Tool Registry

(defvar *tools* (make-hash-table :test #'equal)
  "Hash table mapping tool names to tool definitions")

(defun register-tool (name description input-schema handler)
  "Register a tool with the given NAME, DESCRIPTION, INPUT-SCHEMA, and HANDLER.
HANDLER is a function that takes (args session) and returns a result string."
  (setf (gethash name *tools*)
        (make-tool-definition
         :name name
         :description description
         :input-schema input-schema
         :handler handler)))

(defun get-tool (name)
  "Get a tool definition by NAME. Returns nil if not found."
  (gethash name *tools*))

(defun list-tools ()
  "Return a list of all registered tool definitions."
  (loop for tool being the hash-values of *tools*
        collect tool))

(defun tools-for-mcp ()
  "Format all tools for MCP tools/list response."
  (loop for tool being the hash-values of *tools*
        collect `(("name" . ,(tool-name tool))
                  ("description" . ,(tool-description tool))
                  ("inputSchema" . ,(tool-input-schema tool)))))

;;; Argument helpers

(defun get-arg (args name &optional default)
  "Get argument NAME from args alist, with optional DEFAULT."
  (let ((pair (assoc name args :test #'string=)))
    (if pair (cdr pair) default)))

(defun require-arg (args name)
  "Get required argument NAME from args alist. Signals invalid-params if missing."
  (let ((pair (assoc name args :test #'string=)))
    (unless pair
      (error 'chatterbox.conditions:invalid-params
             :message (format nil "Missing required argument: ~a" name)))
    (cdr pair)))

;;; Argument validation

(defun validate-tool-args (args schema)
  "Validate ARGS against the tool's input SCHEMA."
  (let ((required (cdr (assoc "required" schema :test #'string=))))
    (dolist (req-name required)
      (unless (assoc req-name args :test #'string=)
        (error 'chatterbox.conditions:invalid-params
               :message (format nil "Missing required argument: ~a" req-name)))))
  t)

;;; Tool calling

(defun call-tool (name args session)
  "Call tool NAME with ARGS in the context of SESSION."
  (let ((tool (get-tool name)))
    (unless tool
      (error 'chatterbox.conditions:method-not-found
             :message (format nil "Tool not found: ~a" name)))
    (validate-tool-args args (tool-input-schema tool))
    (funcall (tool-handler tool) args session)))

;;; IRC Tool Definitions

(defun define-irc-tools ()
  "Define the IRC MCP tools."

  ;; irc-connect
  (register-tool
   "irc-connect"
   "Connect to an IRC server. Creates connection and starts background message loop."
   '(("type" . "object")
     ("required" . ("host" "nick"))
     ("properties" . (("host" . (("type" . "string")
                                 ("description" . "IRC server hostname")))
                      ("nick" . (("type" . "string")
                                 ("description" . "Nickname to use")))
                      ("port" . (("type" . "integer")
                                 ("description" . "Server port (default 6667)")))
                      ("password" . (("type" . "string")
                                     ("description" . "Server password (optional)")))
                      ("ssl" . (("type" . "boolean")
                                ("description" . "Use SSL (default false)"))))))
   (lambda (args session)
     (irc-connect session
                  :host (require-arg args "host")
                  :nick (require-arg args "nick")
                  :port (or (get-arg args "port") 6667)
                  :password (get-arg args "password")
                  :ssl (get-arg args "ssl"))))

  ;; irc-disconnect
  (register-tool
   "irc-disconnect"
   "Disconnect from the IRC server gracefully."
   '(("type" . "object")
     ("properties" . (("message" . (("type" . "string")
                                    ("description" . "Quit message (optional)"))))))
   (lambda (args session)
     (irc-disconnect session
                     :message (or (get-arg args "message")
                                  "Chatterbox signing off"))))

  ;; irc-join
  (register-tool
   "irc-join"
   "Join an IRC channel."
   '(("type" . "object")
     ("required" . ("channel"))
     ("properties" . (("channel" . (("type" . "string")
                                    ("description" . "Channel name (e.g. #mychannel)")))
                      ("key" . (("type" . "string")
                                ("description" . "Channel key for password-protected channels"))))))
   (lambda (args session)
     (irc-join session
               (require-arg args "channel")
               :key (get-arg args "key"))))

  ;; irc-part
  (register-tool
   "irc-part"
   "Leave an IRC channel."
   '(("type" . "object")
     ("required" . ("channel"))
     ("properties" . (("channel" . (("type" . "string")
                                    ("description" . "Channel to leave")))
                      ("message" . (("type" . "string")
                                    ("description" . "Part message (optional)"))))))
   (lambda (args session)
     (irc-part session
               (require-arg args "channel")
               :message (get-arg args "message"))))

  ;; irc-send
  (register-tool
   "irc-send"
   "Send a message to a channel or user."
   '(("type" . "object")
     ("required" . ("target" "message"))
     ("properties" . (("target" . (("type" . "string")
                                   ("description" . "Channel name (#foo) or nick for DM")))
                      ("message" . (("type" . "string")
                                    ("description" . "Message to send"))))))
   (lambda (args session)
     (irc-send session
               (require-arg args "target")
               (require-arg args "message"))))

  ;; irc-read
  (register-tool
   "irc-read"
   "Read messages from the buffer. Returns formatted messages with optional filters."
   '(("type" . "object")
     ("properties" . (("channel" . (("type" . "string")
                                    ("description" . "Filter by channel (use \"private\" for DMs)")))
                      ("from" . (("type" . "string")
                                 ("description" . "Filter by sender nick")))
                      ("limit" . (("type" . "integer")
                                  ("description" . "Max messages to return (default 50)")))
                      ("since" . (("type" . "string")
                                  ("description" . "Only messages after this time (seconds ago, e.g. \"60\" for last minute)"))))))
   (lambda (args session)
     (irc-read session
               :channel (get-arg args "channel")
               :from (get-arg args "from")
               :limit (get-arg args "limit")
               :since (get-arg args "since"))))

  ;; irc-who
  (register-tool
   "irc-who"
   "List users in a channel."
   '(("type" . "object")
     ("required" . ("channel"))
     ("properties" . (("channel" . (("type" . "string")
                                    ("description" . "Channel to list users for"))))))
   (lambda (args session)
     (irc-who session (require-arg args "channel"))))

  ;; irc-status
  (register-tool
   "irc-status"
   "Get current connection status including server, nick, channels, and buffer size."
   `(("type" . "object")
     ("properties" . ,(make-hash-table :test #'equal)))
   (lambda (args session)
     (declare (ignore args))
     (irc-status session))))

;; Initialize tools on load
(define-irc-tools)
