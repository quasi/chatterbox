;;; tests/tools-tests.lisp
;;; ABOUTME: Tests for tool registration, schemas, and dispatch

(in-package #:chatterbox/tests)

(def-suite tools-tests :description "Tool registry and schema tests")
(in-suite tools-tests)

;;; Tool registry

(test all-tools-registered
  "All 8 IRC tools are registered."
  (is (= 8 (length (list-tools)))))

(test each-tool-has-name
  "Every registered tool has a non-empty name."
  (dolist (tool (list-tools))
    (is (plusp (length (tool-name tool))))))

(test each-tool-has-description
  "Every registered tool has a non-empty description."
  (dolist (tool (list-tools))
    (is (plusp (length (tool-description tool))))))

(test each-tool-has-handler
  "Every registered tool has a function handler."
  (dolist (tool (list-tools))
    (is (functionp (tool-handler tool)))))

(test each-tool-has-schema
  "Every registered tool has an input schema with type=object."
  (dolist (tool (list-tools))
    (let ((schema (tool-input-schema tool)))
      (is (not (null schema)))
      (is (string= "object" (cdr (assoc "type" schema :test #'string=)))))))

(test get-tool-returns-nil-for-unknown
  "get-tool returns nil for non-existent tool."
  (is (null (get-tool "nonexistent-tool"))))

(test get-tool-finds-registered-tool
  "get-tool finds a registered tool by name."
  (is (not (null (get-tool "irc-status"))))
  (is (string= "irc-status" (tool-name (get-tool "irc-status")))))

;;; Tool schemas — required arguments

(test irc-connect-requires-host-and-nick
  "irc-connect schema requires host and nick."
  (let* ((tool (get-tool "irc-connect"))
         (required (cdr (assoc "required" (tool-input-schema tool) :test #'string=))))
    (is (member "host" required :test #'string=))
    (is (member "nick" required :test #'string=))))

(test irc-join-requires-channel
  "irc-join schema requires channel."
  (let* ((tool (get-tool "irc-join"))
         (required (cdr (assoc "required" (tool-input-schema tool) :test #'string=))))
    (is (member "channel" required :test #'string=))))

(test irc-send-requires-target-and-message
  "irc-send schema requires target and message."
  (let* ((tool (get-tool "irc-send"))
         (required (cdr (assoc "required" (tool-input-schema tool) :test #'string=))))
    (is (member "target" required :test #'string=))
    (is (member "message" required :test #'string=))))

(test irc-status-no-required-args
  "irc-status has no required arguments."
  (let* ((tool (get-tool "irc-status"))
         (required (cdr (assoc "required" (tool-input-schema tool) :test #'string=))))
    (is (null required))))

(test irc-read-no-required-args
  "irc-read has no required arguments (all filters optional)."
  (let* ((tool (get-tool "irc-read"))
         (required (cdr (assoc "required" (tool-input-schema tool) :test #'string=))))
    (is (null required))))

;;; Argument validation

(test validate-missing-required-arg-signals
  "Missing required argument signals invalid-params."
  (signals invalid-params
    (validate-tool-args nil '(("required" . ("host"))))))

(test validate-present-required-arg-passes
  "Present required argument passes validation."
  (is (eq t (validate-tool-args
             '(("host" . "irc.example.com"))
             '(("required" . ("host")))))))

;;; Tool dispatch

(test call-unknown-tool-signals
  "Calling unknown tool signals method-not-found."
  (signals method-not-found
    (call-tool "nonexistent" nil (make-irc-session))))

(test call-irc-status-without-connection
  "irc-status works without active connection."
  (let* ((session (make-irc-session))
         (result (call-tool "irc-status" nil session)))
    (is (stringp result))
    (is (search "Connected: no" result))))

(test call-irc-connect-missing-host-signals
  "irc-connect without host signals invalid-params."
  (let ((session (make-irc-session)))
    (signals invalid-params
      (call-tool "irc-connect"
                 '(("nick" . "testbot"))
                 session))))

;;; tools-for-mcp format

(test tools-for-mcp-returns-list
  "tools-for-mcp returns a list of tool definitions."
  (let ((tools (tools-for-mcp)))
    (is (listp tools))
    (is (= 8 (length tools)))
    ;; Each entry has name, description, inputSchema
    (dolist (tool tools)
      (is (stringp (cdr (assoc "name" tool :test #'string=))))
      (is (stringp (cdr (assoc "description" tool :test #'string=))))
      (is (not (null (assoc "inputSchema" tool :test #'string=)))))))
