;;; src/session.lisp
;;; ABOUTME: IRC session state and thread-safe message buffer

(in-package #:chatterbox.session)

;;; Message entries

(defstruct (message-entry (:conc-name entry-))
  "A single buffered IRC message"
  (timestamp 0 :type integer)         ; universal-time
  (channel nil :type (or string null)) ; channel name, or nil for DMs
  (nick "" :type string)              ; sender nick
  (type :privmsg :type keyword)       ; :privmsg :notice :join :part :quit :topic :kick :nick
  (content "" :type string))          ; message text

;;; IRC session

(defstruct (irc-session (:conc-name session-))
  "State for one IRC connection"
  (connection nil)                             ; birch:connection or nil
  (thread nil)                                 ; bt:thread running message loop or nil
  (messages nil :type list)                    ; list of message-entry (newest first)
  (message-lock (bt:make-lock "irc-messages")) ; thread-safe buffer access
  (max-messages 1000 :type integer)            ; buffer capacity
  (connected-p nil :type boolean))             ; connection state

(defvar *session* (make-irc-session)
  "The global IRC session for this server instance.")

;;; Thread-safe buffer operations

(defun buffer-message (session entry)
  "Add a message-entry to the session buffer (thread-safe).
   Drops oldest messages when buffer exceeds max-messages."
  (bt:with-lock-held ((session-message-lock session))
    (push entry (session-messages session))
    ;; Trim if over capacity
    (when (> (length (session-messages session))
             (session-max-messages session))
      (setf (session-messages session)
            (subseq (session-messages session)
                    0 (session-max-messages session))))))

(defun read-messages (session &key channel from limit since)
  "Read messages from the buffer with optional filters (thread-safe).
   CHANNEL — only messages from this channel (\"private\" for DMs).
   FROM — only messages from this nick.
   LIMIT — max messages to return (default 50).
   SINCE — only messages after this universal-time.
   Returns messages in chronological order (oldest first)."
  (let ((limit (or limit 50)))
    (bt:with-lock-held ((session-message-lock session))
      (let ((filtered
              (loop for msg in (session-messages session)
                    when (and (or (null channel)
                                  (if (string-equal channel "private")
                                      (null (entry-channel msg))
                                      (string-equal channel (entry-channel msg))))
                              (or (null from)
                                  (string-equal from (entry-nick msg)))
                              (or (null since)
                                  (> (entry-timestamp msg) since)))
                      collect msg)))
        ;; Messages are newest-first in buffer; take last N and reverse
        (let ((trimmed (if (> (length filtered) limit)
                           (subseq filtered 0 limit)
                           filtered)))
          (nreverse trimmed))))))

(defun clear-messages (session)
  "Clear all messages from the buffer (thread-safe)."
  (bt:with-lock-held ((session-message-lock session))
    (setf (session-messages session) nil)))

(defun buffer-size (session)
  "Return the number of messages currently in the buffer (thread-safe)."
  (bt:with-lock-held ((session-message-lock session))
    (length (session-messages session))))
