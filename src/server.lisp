;;; src/server.lisp
;;; ABOUTME: Chatterbox MCP server entry point

(in-package #:chatterbox)

(defun start ()
  "Start the Chatterbox MCP server. Reads from stdin, writes to stdout."
  (let* ((server (make-server :name "chatterbox" :version "0.1.0"))
         (session (make-irc-session)))
    (register-irc-tools server session)
    (unwind-protect
        (run-server server)
      ;; Best-effort cleanup — silence errors so they don't mask the original condition
      (when (session-connected-p session)
        (ignore-errors (chatterbox.irc:irc-disconnect session))))))
