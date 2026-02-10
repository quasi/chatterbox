# AGENT.md — Contributing Guidelines for Chatterbox

## What Is Chatterbox?

An MCP server that exposes IRC operations as tools, enabling AI agents to communicate over IRC. Built on the birch IRC library.

## Build & Test

```bash
# Load system
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox)" \
     --eval "(chatterbox:start)"

# Run tests
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox/tests)" \
     --eval "(asdf:test-system :chatterbox)"

# Or from REPL
(ql:quickload :chatterbox/tests)
(5am:run! 'chatterbox/tests::chatterbox-tests)
```

## Architecture

```
MCP Client (stdio JSON-RPC)
    │
    ▼
┌─────────────────────────────┐
│  chatterbox (server.lisp)   │ ← Request dispatch
│  chatterbox.tools           │ ← 8 IRC tools
│  chatterbox.irc             │ ← IRC operations
│  chatterbox.session         │ ← Thread-safe message buffer
│  birch                      │ ← IRC protocol
└─────────────────────────────┘
    │ TCP
    ▼
IRC Server
```

### Key Design Decisions

1. **Push→Pull bridge**: IRC is push-based; MCP is pull-based. Background thread runs birch's `process-message-loop`, buffering events. `irc-read` polls the buffer.

2. **Thread safety**: All buffer access goes through `session-message-lock` via `bt:with-lock-held`.

3. **DM handling**: Birch's `make-channel` rejects non-channel targets (nicks) for DMs. We wrap the message loop in `handler-bind` to invoke `abort` restart, giving events a nil channel = DM indicator.

4. **Single connection**: One IRC connection per server instance. Multi-connection is a future enhancement.

## Package Structure

| Package | Purpose |
|---------|---------|
| `chatterbox.conditions` | JSON-RPC error hierarchy |
| `chatterbox.json-rpc` | JSON-RPC 2.0 protocol |
| `chatterbox.transport` | Stdio NDJSON transport |
| `chatterbox.session` | IRC session + message buffer |
| `chatterbox.irc` | IRC operations via birch |
| `chatterbox.tools` | Tool registry + definitions |
| `chatterbox` | Server entry point |

## Code Conventions

- **Naming**: `kebab-case` for all symbols. Tool names use `irc-` prefix.
- **Structs** for data (message-entry, irc-session, tool-definition, json-rpc-request/response).
- **Conditions** for errors, not return codes.
- **Thread safety**: Always use `bt:with-lock-held` for buffer access.

## Tools

| Tool | Required Params | Description |
|------|----------------|-------------|
| `irc-connect` | host, nick | Connect to IRC server |
| `irc-disconnect` | — | Disconnect gracefully |
| `irc-join` | channel | Join a channel |
| `irc-part` | channel | Leave a channel |
| `irc-send` | target, message | Send message to channel/nick |
| `irc-read` | — | Poll message buffer with filters |
| `irc-who` | channel | List users in channel |
| `irc-status` | — | Connection info |

## Testing

- Tests use FiveAM with suites: `session-tests`, `tools-tests`, `integration-tests`
- No live IRC connection needed for tests — session/buffer/protocol tested in isolation
- Live IRC testing done manually against local ngircd

## Dependencies

- `birch` — IRC client library
- `yason` — JSON parsing
- `bordeaux-threads` — Threading
- `alexandria` — Utilities
- `local-time` — Timestamp formatting
- `fiveam` — Testing (test system only)
