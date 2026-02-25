# Design: Refactor chatterbox to use cl-mcp

**Date:** 2026-02-25
**Status:** Approved

## Goal

Replace chatterbox's hand-rolled MCP stack with the cl-mcp library. chatterbox was written before cl-mcp existed and duplicates its conditions, JSON-RPC, transport, and protocol dispatch. The refactor eliminates that duplication.

## Reference

Pattern from `../cl-mcp-server`: `make-server` → `define-builtin-tools server session` → `cl-mcp:run-server`. Server entry point collapses to ~7 lines.

## File Changes

### Delete
- `src/conditions.lisp` — replaced by `cl-mcp.conditions`
- `src/json-rpc.lisp` — replaced by `cl-mcp.json-rpc`
- `src/transport.lisp` — replaced by `cl-mcp.transport`
- `tests/integration-tests.lisp` — tested cl-mcp internals; cl-mcp has its own tests

### Keep unchanged
- `src/session.lisp` — IRC-specific, no MCP involvement
- `src/irc.lisp` — IRC operations, no MCP involvement
- `tests/session-tests.lisp` — IRC session tests, no MCP involvement

### Rewrite

**`chatterbox.asd`**
- Add `#:cl-mcp` to `:depends-on`
- Remove `conditions`, `json-rpc`, `transport` from `:components`

**`src/packages.lisp`**
- Remove `chatterbox.conditions`, `chatterbox.json-rpc`, `chatterbox.transport` packages
- `chatterbox.tools` uses `cl-mcp.conditions` for `invalid-params`/`method-not-found`
- `chatterbox` package uses `cl-mcp` + `cl-mcp-server.session`; drops everything else

**`src/tools.lisp`**
- Remove tool registry (`*tools*` defvar, `register-tool`, `get-tool`, `list-tools`, `tools-for-mcp`, `call-tool`, `validate-tool-args`, `tool-definition` struct)
- Keep `get-arg` / `require-arg` helpers (used by handlers)
- Single exported function: `register-irc-tools (server session)`
- All 8 IRC tool lambdas capture `session` from closure; handler signature is `(lambda (args) ...)`

**`src/server.lisp`**
- Remove all MCP protocol handlers (`handle-initialize`, `handle-tools-list`, `handle-tools-call`, `handle-request`)
- Remove `run-server` loop (cl-mcp owns this)
- `start` creates server + session, calls `register-irc-tools`, wraps `cl-mcp:run-server` in `unwind-protect` for IRC cleanup

**`tests/packages.lisp`**
- Remove imports of deleted packages

**`tests/tools-tests.lisp`**
- Replace global `*tools*` access with per-test server fixture
- Fixture: `(cl-mcp:make-server ...)` + `(make-irc-session)` + `(register-irc-tools server session)`
- Registry access: `(cl-mcp.tools:list-tools (cl-mcp:mcp-server-tools server))`
- Handler dispatch: `(cl-mcp.tools:call-tool registry name args)`

## Key Design Points

**Session in closures:** Tool handlers change from `(lambda (args session) ...)` to `(lambda (args) ...)` with session captured at registration time. This matches cl-mcp's handler contract.

**No app-specific conditions:** chatterbox has no domain conditions beyond what cl-mcp provides. The `chatterbox.conditions` package is deleted entirely with no replacement.

**Cleanup preserved:** The `unwind-protect` IRC disconnect on server exit stays in `start`, wrapping `cl-mcp:run-server`.

## New `server.lisp` shape

```lisp
(defun start ()
  (let* ((server (cl-mcp:make-server :name "chatterbox" :version "0.1.0"))
         (session (make-irc-session)))
    (chatterbox.tools:register-irc-tools server session)
    (unwind-protect
        (cl-mcp:run-server server)
      (when (session-connected-p session)
        (ignore-errors (irc-disconnect session))))))
```

## New `tools.lisp` shape

```lisp
(defun register-irc-tools (server session)
  (cl-mcp:register-tool server "irc-connect"
    :description "Connect to an IRC server."
    :schema '(("type" . "object") ("required" . ("host" "nick")) ...)
    :handler (lambda (args)
               (chatterbox.irc:irc-connect session
                 :host (require-arg args "host")
                 :nick (require-arg args "nick") ...)))
  ;; ... 7 more tools
  )
```
