# cl-mcp Refactor Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace chatterbox's hand-rolled MCP stack with the cl-mcp library, deleting ~300 lines of duplicated conditions/JSON-RPC/transport/protocol-dispatch code.

**Architecture:** Delete `src/conditions.lisp`, `src/json-rpc.lisp`, `src/transport.lisp` and all MCP protocol dispatch. `src/tools.lisp` becomes a single `register-irc-tools (server session)` function using `cl-mcp:register-tool`; handlers close over `session`. `src/server.lisp` collapses to `make-server → register-irc-tools → cl-mcp:run-server`. Reference pattern: `../cl-mcp-server/src/server.lisp` and `tools.lisp`.

**Tech Stack:** Common Lisp, SBCL, cl-mcp, birch, FiveAM

---

### Task 1: Update ASD — add cl-mcp dep, remove deleted files

**Files:**
- Modify: `chatterbox.asd`

**Step 1: Rewrite chatterbox.asd**

```lisp
(asdf:defsystem #:chatterbox
  :description "IRC MCP Server — exposes IRC operations as MCP tools for agent communication"
  :author "Abhijit Rao <quasi@quasilabs.com>"
  :license "MIT"
  :version "0.1.0"
  :depends-on (#:cl-mcp
               #:birch
               #:yason
               #:bordeaux-threads
               #:alexandria)
  :serial t
  :components ((:module "src"
                :serial t
                :components ((:file "packages")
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
                             (:file "tools-tests"))))
  :perform (asdf:test-op (o c)
             (uiop:symbol-call :fiveam :run!
                               (uiop:find-symbol* :chatterbox-tests
                                                   :chatterbox/tests))))
```

Note: `conditions`, `json-rpc`, `transport` removed from `:components`; `integration-tests` removed from test system.

**Step 2: Commit**

```bash
git add chatterbox.asd
git commit -m "chore: update ASD — add cl-mcp dep, remove deleted files"
```

---

### Task 2: Delete source files and integration tests

**Files:**
- Delete: `src/conditions.lisp`
- Delete: `src/json-rpc.lisp`
- Delete: `src/transport.lisp`
- Delete: `tests/integration-tests.lisp`

**Step 1: Delete the files**

```bash
rm src/conditions.lisp src/json-rpc.lisp src/transport.lisp
rm tests/integration-tests.lisp
```

**Step 2: Commit**

```bash
git add -u
git commit -m "chore: delete MCP stack files superseded by cl-mcp"
```

Note: `git add -u` stages deletions only (no new files at this point).

---

### Task 3: Rewrite src/packages.lisp

**Files:**
- Modify: `src/packages.lisp`

**Step 1: Rewrite packages.lisp**

Remove `chatterbox.conditions`, `chatterbox.json-rpc`, `chatterbox.transport`. Slim `chatterbox.tools` to one export. `chatterbox` package uses `cl-mcp`.

```lisp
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
        #:cl-mcp
        #:chatterbox.session
        #:chatterbox.tools)
  (:export
   #:start))
```

**Step 2: Commit**

```bash
git add src/packages.lisp
git commit -m "refactor: slim packages.lisp — remove MCP packages, use cl-mcp"
```

---

### Task 4: Rewrite src/tools.lisp

**Files:**
- Modify: `src/tools.lisp`

**Step 1: Rewrite tools.lisp**

Remove everything except `get-arg`/`require-arg` helpers and the new `register-irc-tools` function. Handlers close over `session`; signature is `(lambda (args) ...)`.

```lisp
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
```

**Step 2: Commit**

```bash
git add src/tools.lisp
git commit -m "refactor: rewrite tools.lisp — register-irc-tools closes over session via cl-mcp"
```

---

### Task 5: Rewrite src/server.lisp

**Files:**
- Modify: `src/server.lisp`

**Step 1: Rewrite server.lisp**

All MCP protocol handlers are gone — cl-mcp owns those. Just server setup and cleanup.

```lisp
;;; src/server.lisp
;;; ABOUTME: Chatterbox MCP server entry point

(in-package #:chatterbox)

(defun start ()
  "Start the Chatterbox MCP server. Reads from stdin, writes to stdout."
  (let* ((server (cl-mcp:make-server :name "chatterbox" :version "0.1.0"))
         (session (make-irc-session)))
    (chatterbox.tools:register-irc-tools server session)
    (unwind-protect
        (cl-mcp:run-server server)
      (when (session-connected-p session)
        (ignore-errors (irc-disconnect session))))))
```

**Step 2: Commit**

```bash
git add src/server.lisp
git commit -m "refactor: rewrite server.lisp — delegate MCP loop to cl-mcp:run-server"
```

---

### Task 6: Rewrite tests/packages.lisp

**Files:**
- Modify: `tests/packages.lisp`

**Step 1: Rewrite tests/packages.lisp**

Remove all imports from deleted packages. Import conditions from `cl-mcp.conditions`.

```lisp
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
```

**Step 2: Commit**

```bash
git add tests/packages.lisp
git commit -m "refactor: update test package — remove deleted imports, use cl-mcp.conditions"
```

---

### Task 7: Rewrite tests/tools-tests.lisp

**Files:**
- Modify: `tests/tools-tests.lisp`

**Step 1: Rewrite tools-tests.lisp**

Replace global `*tools*` with a per-test fixture. The master `chatterbox-tests` suite moves here (was in the now-deleted integration-tests.lisp). Tool dispatch now goes through `cl-mcp.tools:call-tool` on the registry directly.

```lisp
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
```

**Step 2: Commit**

```bash
git add tests/tools-tests.lisp
git commit -m "refactor: rewrite tools-tests — fixture-based, cl-mcp.tools API"
```

---

### Task 8: Run full test suite and verify

**Step 1: Load and run tests**

```bash
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox/tests)" \
     --eval "(asdf:test-system :chatterbox)" \
     --eval "(uiop:quit)"
```

Expected: all tests in `session-tests` and `tools-tests` pass. No references to deleted packages.

**Step 2: If tests pass, final commit**

```bash
git add -u
git commit -m "refactor: complete cl-mcp integration — remove hand-rolled MCP stack"
```

**Step 3: Update AGENT.md — fix the package table**

In `AGENT.md`, the Package Structure table lists `chatterbox.conditions`, `chatterbox.json-rpc`, `chatterbox.transport`. Remove those rows. Also update the Dependencies section to list `cl-mcp`.

```bash
git add AGENT.md
git commit -m "docs: update AGENT.md — reflect cl-mcp refactor"
```
