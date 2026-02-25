;;; src/tools.lisp
;;; ABOUTME: IRC MCP tool definitions — registers 8 tools on a cl-mcp server

(in-package #:chatterbox.tools)

;;; Argument helpers

(defun get-arg (args name &optional default)
  "Get argument NAME from args alist, with optional DEFAULT."
  (let ((pair (assoc name args :test #'string=)))
    (if pair (cdr pair) default)))

(defun require-arg (args name)
  "Get required argument NAME from args alist. Signals invalid-params if missing."
  (let ((pair (assoc name args :test #'string=)))
    (unless pair
      (error 'cl-mcp.conditions:invalid-params
             :message (format nil "Missing required argument: ~a" name)))
    (cdr pair)))

;;; Tool Registration

(defun register-irc-tools (server session)
  "Register all 8 IRC tools on SERVER, closing over SESSION."

  (cl-mcp:register-tool server "irc-connect"
    :description "Connect to an IRC server. Creates connection and starts background message loop."
    :schema '(("type" . "object")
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
    :handler (lambda (args)
               (irc-connect session
                            :host (require-arg args "host")
                            :nick (require-arg args "nick")
                            :port (or (get-arg args "port") 6667)
                            :password (get-arg args "password")
                            :ssl (get-arg args "ssl"))))

  (cl-mcp:register-tool server "irc-disconnect"
    :description "Disconnect from the IRC server gracefully."
    :schema '(("type" . "object")
              ("properties" . (("message" . (("type" . "string")
                                             ("description" . "Quit message (optional)"))))))
    :handler (lambda (args)
               (irc-disconnect session
                               :message (or (get-arg args "message")
                                            "Chatterbox signing off"))))

  (cl-mcp:register-tool server "irc-join"
    :description "Join an IRC channel."
    :schema '(("type" . "object")
              ("required" . ("channel"))
              ("properties" . (("channel" . (("type" . "string")
                                             ("description" . "Channel name (e.g. #mychannel)")))
                               ("key" . (("type" . "string")
                                         ("description" . "Channel key for password-protected channels"))))))
    :handler (lambda (args)
               (irc-join session
                         (require-arg args "channel")
                         :key (get-arg args "key"))))

  (cl-mcp:register-tool server "irc-part"
    :description "Leave an IRC channel."
    :schema '(("type" . "object")
              ("required" . ("channel"))
              ("properties" . (("channel" . (("type" . "string")
                                             ("description" . "Channel to leave")))
                               ("message" . (("type" . "string")
                                             ("description" . "Part message (optional)"))))))
    :handler (lambda (args)
               (irc-part session
                         (require-arg args "channel")
                         :message (get-arg args "message"))))

  (cl-mcp:register-tool server "irc-send"
    :description "Send a message to a channel or user."
    :schema '(("type" . "object")
              ("required" . ("target" "message"))
              ("properties" . (("target" . (("type" . "string")
                                            ("description" . "Channel name (#foo) or nick for DM")))
                               ("message" . (("type" . "string")
                                             ("description" . "Message to send"))))))
    :handler (lambda (args)
               (irc-send session
                         (require-arg args "target")
                         (require-arg args "message"))))

  (cl-mcp:register-tool server "irc-read"
    :description "Read messages from the buffer. Returns formatted messages with optional filters."
    :schema '(("type" . "object")
              ("properties" . (("channel" . (("type" . "string")
                                             ("description" . "Filter by channel (use \"private\" for DMs)")))
                               ("from" . (("type" . "string")
                                          ("description" . "Filter by sender nick")))
                               ("limit" . (("type" . "integer")
                                           ("description" . "Max messages to return (default 50)")))
                               ("since" . (("type" . "string")
                                           ("description" . "Only messages after this time (seconds ago, e.g. \"60\" for last minute)"))))))
    :handler (lambda (args)
               (irc-read session
                         :channel (get-arg args "channel")
                         :from (get-arg args "from")
                         :limit (get-arg args "limit")
                         :since (get-arg args "since"))))

  (cl-mcp:register-tool server "irc-who"
    :description "List users in a channel."
    :schema '(("type" . "object")
              ("required" . ("channel"))
              ("properties" . (("channel" . (("type" . "string")
                                             ("description" . "Channel to list users for"))))))
    :handler (lambda (args)
               (irc-who session (require-arg args "channel"))))

  (cl-mcp:register-tool server "irc-status"
    :description "Get current connection status including server, nick, channels, and buffer size."
    :schema `(("type" . "object")
              ("properties" . ,(make-hash-table :test #'equal)))
    :handler (lambda (args)
               (declare (ignore args))
               (irc-status session))))
