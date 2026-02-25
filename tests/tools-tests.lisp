;;; tests/tools-tests.lisp
;;; ABOUTME: Tests for IRC tool registration and dispatch

(in-package #:chatterbox/tests)

(def-suite tools-tests :description "Tool registry and schema tests")
(in-suite tools-tests)

;;; Fixture: fresh server + session with all 8 tools registered

(def-fixture irc-tools-fixture ()
  (let* ((server (cl-mcp:make-server :name "test" :version "0.0.0"))
         (session (make-irc-session))
         (registry (cl-mcp:mcp-server-tools server)))
    (register-irc-tools server session)
    (&body)))

;;; Tool registration

(test all-tools-registered
  "All 8 IRC tools are registered."
  (with-fixture irc-tools-fixture ()
    (is (= 8 (length (cl-mcp.tools:list-tools registry))))))

(test each-tool-has-name
  "Every registered tool has a non-empty name."
  (with-fixture irc-tools-fixture ()
    (dolist (tool (cl-mcp.tools:list-tools registry))
      (is (plusp (length (cl-mcp.tools:tool-name tool)))))))

(test each-tool-has-description
  "Every registered tool has a non-empty description."
  (with-fixture irc-tools-fixture ()
    (dolist (tool (cl-mcp.tools:list-tools registry))
      (is (plusp (length (cl-mcp.tools:tool-description tool)))))))

(test each-tool-has-handler
  "Every registered tool has a function handler."
  (with-fixture irc-tools-fixture ()
    (dolist (tool (cl-mcp.tools:list-tools registry))
      (is (functionp (cl-mcp.tools:tool-handler tool))))))

(test each-tool-has-schema
  "Every registered tool has an input schema with type=object."
  (with-fixture irc-tools-fixture ()
    (dolist (tool (cl-mcp.tools:list-tools registry))
      (let ((schema (cl-mcp.tools:tool-input-schema tool)))
        (is (not (null schema)))
        (is (string= "object" (cdr (assoc "type" schema :test #'string=))))))))

(test get-tool-returns-nil-for-unknown
  "get-tool returns nil for non-existent tool."
  (with-fixture irc-tools-fixture ()
    (is (null (cl-mcp.tools:get-tool registry "nonexistent-tool")))))

(test get-tool-finds-registered-tool
  "get-tool finds a registered tool by name."
  (with-fixture irc-tools-fixture ()
    (is (not (null (cl-mcp.tools:get-tool registry "irc-status"))))
    (is (string= "irc-status"
                 (cl-mcp.tools:tool-name
                  (cl-mcp.tools:get-tool registry "irc-status"))))))

;;; Tool schemas — required arguments

(test irc-connect-requires-host-and-nick
  "irc-connect schema requires host and nick."
  (with-fixture irc-tools-fixture ()
    (let* ((tool (cl-mcp.tools:get-tool registry "irc-connect"))
           (required (cdr (assoc "required"
                                 (cl-mcp.tools:tool-input-schema tool)
                                 :test #'string=))))
      (is (member "host" required :test #'string=))
      (is (member "nick" required :test #'string=)))))

(test irc-join-requires-channel
  "irc-join schema requires channel."
  (with-fixture irc-tools-fixture ()
    (let* ((tool (cl-mcp.tools:get-tool registry "irc-join"))
           (required (cdr (assoc "required"
                                 (cl-mcp.tools:tool-input-schema tool)
                                 :test #'string=))))
      (is (member "channel" required :test #'string=)))))

(test irc-send-requires-target-and-message
  "irc-send schema requires target and message."
  (with-fixture irc-tools-fixture ()
    (let* ((tool (cl-mcp.tools:get-tool registry "irc-send"))
           (required (cdr (assoc "required"
                                 (cl-mcp.tools:tool-input-schema tool)
                                 :test #'string=))))
      (is (member "target" required :test #'string=))
      (is (member "message" required :test #'string=)))))

(test irc-status-no-required-args
  "irc-status has no required arguments."
  (with-fixture irc-tools-fixture ()
    (let* ((tool (cl-mcp.tools:get-tool registry "irc-status"))
           (required (cdr (assoc "required"
                                 (cl-mcp.tools:tool-input-schema tool)
                                 :test #'string=))))
      (is (null required)))))

(test irc-read-no-required-args
  "irc-read has no required arguments (all filters optional)."
  (with-fixture irc-tools-fixture ()
    (let* ((tool (cl-mcp.tools:get-tool registry "irc-read"))
           (required (cdr (assoc "required"
                                 (cl-mcp.tools:tool-input-schema tool)
                                 :test #'string=))))
      (is (null required)))))

;;; Argument validation

(test validate-missing-required-arg-signals
  "Missing required argument signals invalid-params."
  (signals invalid-params
    (cl-mcp.tools:validate-tool-args nil '(("required" . ("host"))))))

(test validate-present-required-arg-passes
  "Present required argument passes validation."
  (is (eq t (cl-mcp.tools:validate-tool-args
             '(("host" . "irc.example.com"))
             '(("required" . ("host")))))))

;;; Tool dispatch

(test call-unknown-tool-signals
  "Calling unknown tool signals method-not-found."
  (with-fixture irc-tools-fixture ()
    (signals method-not-found
      (cl-mcp.tools:call-tool registry "nonexistent" nil))))

(test call-irc-status-without-connection
  "irc-status returns status text without active connection."
  (with-fixture irc-tools-fixture ()
    (let* ((content (cl-mcp.tools:call-tool registry "irc-status" nil))
           (text (cdr (assoc "text" (first content) :test #'string=))))
      (is (search "Connected: no" text)))))

(test call-irc-connect-missing-host-signals
  "irc-connect without host signals invalid-params."
  (with-fixture irc-tools-fixture ()
    (signals invalid-params
      (cl-mcp.tools:call-tool registry "irc-connect"
                              '(("nick" . "testbot"))))))

;;; tools-for-mcp format

(test tools-for-mcp-returns-list
  "tools-for-mcp returns a list of 8 tool definitions."
  (with-fixture irc-tools-fixture ()
    (let ((tools (cl-mcp.tools:tools-for-mcp registry)))
      (is (listp tools))
      (is (= 8 (length tools)))
      (dolist (tool tools)
        (is (stringp (cdr (assoc "name" tool :test #'string=))))
        (is (stringp (cdr (assoc "description" tool :test #'string=))))
        (is (not (null (assoc "inputSchema" tool :test #'string=))))))))

;;; Master suite (was in integration-tests.lisp)

(def-suite chatterbox-tests :description "All chatterbox tests")
(in-suite chatterbox-tests)
(test run-session-tests (run! 'session-tests))
(test run-tools-tests (run! 'tools-tests))
