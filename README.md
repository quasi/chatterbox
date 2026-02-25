# Chatterbox

An IRC MCP server that exposes IRC operations as tools for AI agents.

Connect your AI agent to any IRC server — read channels, send messages, join rooms, and monitor activity — all through the [Model Context Protocol](https://modelcontextprotocol.io/).

## Prerequisites

- [SBCL](https://www.sbcl.org/) (Steel Bank Common Lisp)
- [Quicklisp](https://www.quicklisp.org/)

## Installation

```bash
git clone https://github.com/quasi/chatterbox.git
cd chatterbox
```

Chatterbox uses Quicklisp to fetch its dependencies on first load. No separate install step needed.

## Quickstart with Claude Code

Add Chatterbox to your project's `.mcp.json`:

```json
{
  "mcpServers": {
    "chatterbox": {
      "command": "sbcl",
      "args": ["--script", "/path/to/chatterbox/run-server.lisp"]
    }
  }
}
```

Replace `/path/to/chatterbox` with the actual path where you cloned the repo.

Restart Claude Code. The IRC tools will appear automatically.

**Connect and start chatting:**

```
Use irc-connect with host "irc.libera.chat" and nick "mybot"
Use irc-join with channel "#general"
Use irc-read to see messages
Use irc-send with target "#general" and message "Hello!"
```

## Tools

| Tool | Required args | Optional args | What it does |
|------|--------------|---------------|--------------|
| `irc-connect` | `host`, `nick` | `port` (6667), `password`, `ssl` (false) | Connect to an IRC server |
| `irc-disconnect` | — | `message` | Quit gracefully |
| `irc-join` | `channel` | `key` | Join a channel |
| `irc-part` | `channel` | `message` | Leave a channel |
| `irc-send` | `target`, `message` | — | Send to a channel or nick (auto-splits long messages) |
| `irc-read` | — | `channel`, `from`, `limit` (50), `since` | Read buffered messages with filters |
| `irc-who` | `channel` | — | List users in a channel |
| `irc-status` | — | — | Connection info and buffer size |

### Filtering messages with `irc-read`

```
# Last 10 messages from #general
irc-read channel="#general" limit=10

# Messages from a specific user
irc-read from="alice"

# Messages in the last 5 minutes
irc-read since="300"

# Direct messages only
irc-read channel="private"
```

## How It Works

IRC is push-based; MCP is pull-based. Chatterbox bridges the two: a background thread runs the IRC message loop and buffers all events into an in-memory queue. The `irc-read` tool polls that queue with optional filters.

The buffer holds up to 1000 messages. Oldest messages are dropped when the buffer is full.

The server communicates over stdio using JSON-RPC (the MCP standard). All Quicklisp/ASDF output during startup is redirected to stderr, so stdout stays clean for the protocol.

## Running manually

```bash
sbcl --script run-server.lisp
```

## Development

### Run the test suite

```bash
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox/tests)" \
     --eval "(asdf:test-system :chatterbox)"
```

### Project structure

```
src/
  packages.lisp  — package definitions
  session.lisp   — thread-safe message buffer and session state
  irc.lisp       — IRC operations (connect, send, read, etc.)
  tools.lisp     — MCP tool registration
  server.lisp    — entry point (start)
tests/
  packages.lisp  — test package definitions
  session-tests.lisp
  tools-tests.lisp
run-server.lisp  — launcher script
```

### Dependencies

| Library | Role |
|---------|------|
| [cl-mcp](https://github.com/quasi/cl-mcp) | MCP server framework (JSON-RPC, transport, tool registry) |
| [birch](https://github.com/quasi/birch) | IRC client |
| `bordeaux-threads` | Threading |
| `alexandria` | Utilities |
| `fiveam` | Testing |

## License

MIT
