---
name: chatterbox-dev
description: Development skill for contributors working on the Chatterbox IRC MCP server
version: 0.1.0
author: quasi
type: dev
---

# Chatterbox — Dev Skill

IRC MCP server that exposes IRC operations as tools for AI agents. Built on cl-mcp (JSON-RPC transport) and birch (IRC client).

## Quick Reference

```bash
# Load and run server
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox)" \
     --eval "(chatterbox:start)"

# Run full test suite
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox/tests)" \
     --eval "(asdf:test-system :chatterbox)"

# REPL: run tests interactively
(ql:quickload :chatterbox/tests)
(5am:run! 'chatterbox/tests:chatterbox-tests)
```

## Architecture

```dot
digraph arch {
  rankdir=LR
  MCP_Client [label="MCP Client\n(stdio JSON-RPC)"]
  server [label="chatterbox\nserver.lisp"]
  tools [label="chatterbox.tools\n8 IRC tools"]
  irc [label="chatterbox.irc\nIRC operations"]
  session [label="chatterbox.session\nThread-safe buffer"]
  birch [label="birch\nIRC protocol"]
  IRC_Server [label="IRC Server\n(TCP)"]

  MCP_Client -> server
  server -> tools
  tools -> irc
  irc -> session
  irc -> birch
  birch -> IRC_Server
}
```

**Push→Pull bridge**: IRC is push-based; MCP is pull-based. A background thread runs `birch:process-message-loop`, buffering events into `chatterbox.session`. `irc-read` polls the buffer.

## Package Structure

| Package | File | Purpose |
|---------|------|---------|
| `chatterbox.session` | `src/session.lisp` | IRC session state + thread-safe message buffer |
| `chatterbox.irc` | `src/irc.lisp` | IRC operations (connect/send/read/who/status) |
| `chatterbox.tools` | `src/tools.lisp` | MCP tool registration (`register-irc-tools`) |
| `chatterbox` | `src/server.lisp` | Entry point (`start`) |

## Tools (8)

| Tool | Required | Optional | Description |
|------|----------|----------|-------------|
| `irc-connect` | `host`, `nick` | `port` (6667), `password`, `ssl` (false) | Connect, start background loop |
| `irc-disconnect` | — | `message` | Quit gracefully |
| `irc-join` | `channel` | `key` | Join channel |
| `irc-part` | `channel` | `message` | Leave channel |
| `irc-send` | `target`, `message` | — | Send to channel/nick; auto-splits long messages |
| `irc-read` | — | `channel`, `from`, `limit` (50), `since` | Poll buffer with filters |
| `irc-who` | `channel` | — | List users in channel |
| `irc-status` | — | — | Connection info + buffer size |

## Key Design Decisions

**Thread safety**: All buffer access MUST use `bt:with-lock-held` on `session-message-lock`.

**DM handling**: birch's `make-channel` rejects non-channel targets (nicks). `handler-bind` on `birch:invalid-channel-name` invokes `abort` restart → channel slot becomes `nil` → indicates DM in buffer.

**Rapid-disconnect guard**: Background thread tracks disconnect events; ≥3 disconnects within 10 seconds aborts the message loop. Prevents infinite reconnect loops on bad nick/banned scenarios.

**SBCL socket timeout**: Background fd-stream gets a 300s timeout to work around [SBCL bug #1794089](https://bugs.launchpad.net/sbcl/+bug/1794089) where `read-line` blocks forever on closed socket.

**Message splitting**: `irc-send` automatically splits messages exceeding IRC's 512-byte limit, on newlines → word boundaries → hard cuts.

**`reconnect-max-attempts 0`**: Disabled birch auto-reconnect. Let MCP client control retry policy.

## Code Conventions

- `kebab-case` for all symbols; tool names use `irc-` prefix
- Structs for data (`message-entry`, `irc-session`)
- `cl-mcp.conditions` for errors — never return error codes
- All IRC operations check `session-connected-p` before acting

## Testing

- Framework: FiveAM — suites `session-tests`, `tools-tests`
- No live IRC connection needed — buffer and protocol tested in isolation
- Manual live testing against local ngircd
- Tests live in `tests/` (`session-tests.lisp`, `tools-tests.lisp`)

## Dependencies

| Dep | Role |
|-----|------|
| `cl-mcp` | MCP server framework (JSON-RPC, transport, tool registry) |
| `birch` | IRC client library |
| `bordeaux-threads` | Threading (`bt:make-thread`, `bt:with-lock-held`) |
| `alexandria` | Utilities |
| `fiveam` | Testing (test system only) |

## Invariants

- `INV-001`: `session-connected-p` is the liveness sentinel used by all operations. `session-connection` holds the socket handle and is only nilled by `irc-disconnect` (not on crash). After a crash, `session-connected-p` is `nil` but `session-connection` may still be non-nil — always check `session-connected-p`, not `session-connection`
- `INV-002`: All buffer mutations MUST occur under `session-message-lock`
- `INV-003`: Buffer length MUST NOT exceed `session-max-messages` (1000 default)
- `INV-004`: `irc-read` MUST return messages in chronological order (oldest first)
