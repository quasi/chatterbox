# CLAUDE.md

Instructions for Claude Code when working with this repository.

**See [AGENT.md](AGENT.md) for full contributing guidelines.**

## Quick Reference

```bash
# Load and run server
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox)" \
     --eval "(chatterbox:start)"

# Run tests
sbcl --load chatterbox.asd \
     --eval "(ql:quickload :chatterbox/tests)" \
     --eval "(asdf:test-system :chatterbox)"
```

## Key Files

- `src/irc.lisp` — IRC operations (connect, send, read, etc.)
- `src/session.lisp` — Thread-safe message buffer
- `src/tools.lisp` — MCP tool definitions (8 tools)
- `src/server.lisp` — MCP server loop and request dispatch

## Dependencies

@../cl-mcp/CLAUDE.md
