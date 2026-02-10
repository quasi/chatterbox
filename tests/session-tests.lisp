;;; tests/session-tests.lisp
;;; ABOUTME: Tests for IRC session and message buffer

(in-package #:chatterbox/tests)

(def-suite session-tests :description "Session and message buffer tests")
(in-suite session-tests)

;;; Helpers

(defun make-test-session (&key (max-messages 100))
  "Create a fresh session for testing."
  (make-irc-session :max-messages max-messages))

(defun add-test-message (session &key (channel "#test") (nick "alice")
                                      (type :privmsg) (content "hello")
                                      (timestamp (get-universal-time)))
  "Add a test message to the session buffer."
  (buffer-message session
                  (make-message-entry
                   :timestamp timestamp
                   :channel channel
                   :nick nick
                   :type type
                   :content content)))

;;; Session creation

(test session-creation
  "A fresh session starts disconnected with empty buffer."
  (let ((session (make-test-session)))
    (is (null (session-connection session)))
    (is (null (session-thread session)))
    (is (null (session-connected-p session)))
    (is (= 0 (buffer-size session)))))

(test session-default-max-messages
  "Default max-messages is 1000."
  (let ((session (make-irc-session)))
    (is (= 1000 (session-max-messages session)))))

;;; Buffer operations

(test buffer-single-message
  "Buffering a single message increases buffer size."
  (let ((session (make-test-session)))
    (add-test-message session)
    (is (= 1 (buffer-size session)))))

(test buffer-multiple-messages
  "Multiple messages are buffered in order."
  (let ((session (make-test-session))
        (now (get-universal-time)))
    (add-test-message session :nick "alice" :content "first" :timestamp now)
    (add-test-message session :nick "bob" :content "second" :timestamp (1+ now))
    (is (= 2 (buffer-size session)))
    ;; Read returns chronological order (oldest first)
    (let ((msgs (read-messages session)))
      (is (string= "first" (entry-content (first msgs))))
      (is (string= "second" (entry-content (second msgs)))))))

(test buffer-capacity-trimming
  "Buffer trims oldest messages when exceeding max-messages."
  (let ((session (make-test-session :max-messages 3)))
    (dotimes (i 5)
      (add-test-message session :content (format nil "msg-~D" i)
                                :timestamp (+ (get-universal-time) i)))
    (is (= 3 (buffer-size session)))
    ;; Should have messages 2, 3, 4 (oldest trimmed)
    (let ((msgs (read-messages session :limit 10)))
      (is (string= "msg-2" (entry-content (first msgs)))))))

(test clear-messages-empties-buffer
  "clear-messages removes all messages."
  (let ((session (make-test-session)))
    (add-test-message session)
    (add-test-message session)
    (clear-messages session)
    (is (= 0 (buffer-size session)))))

;;; Filtering

(test filter-by-channel
  "read-messages filters by channel."
  (let ((session (make-test-session)))
    (add-test-message session :channel "#foo" :content "foo-msg")
    (add-test-message session :channel "#bar" :content "bar-msg")
    (let ((msgs (read-messages session :channel "#foo")))
      (is (= 1 (length msgs)))
      (is (string= "foo-msg" (entry-content (first msgs)))))))

(test filter-by-private
  "read-messages with channel=private returns DMs (nil channel)."
  (let ((session (make-test-session)))
    (add-test-message session :channel "#public" :content "public")
    (add-test-message session :channel nil :content "dm")
    (let ((msgs (read-messages session :channel "private")))
      (is (= 1 (length msgs)))
      (is (string= "dm" (entry-content (first msgs)))))))

(test filter-by-nick
  "read-messages filters by sender nick."
  (let ((session (make-test-session)))
    (add-test-message session :nick "alice" :content "from-alice")
    (add-test-message session :nick "bob" :content "from-bob")
    (let ((msgs (read-messages session :from "alice")))
      (is (= 1 (length msgs)))
      (is (string= "from-alice" (entry-content (first msgs)))))))

(test filter-by-since
  "read-messages filters by timestamp."
  (let ((session (make-test-session))
        (now (get-universal-time)))
    (add-test-message session :content "old" :timestamp (- now 100))
    (add-test-message session :content "new" :timestamp now)
    (let ((msgs (read-messages session :since (- now 50))))
      (is (= 1 (length msgs)))
      (is (string= "new" (entry-content (first msgs)))))))

(test filter-with-limit
  "read-messages respects limit parameter."
  (let ((session (make-test-session)))
    (dotimes (i 10)
      (add-test-message session :content (format nil "msg-~D" i)
                                :timestamp (+ (get-universal-time) i)))
    (let ((msgs (read-messages session :limit 3)))
      (is (= 3 (length msgs))))))

(test combined-filters
  "Multiple filters combine with AND."
  (let ((session (make-test-session)))
    (add-test-message session :channel "#test" :nick "alice" :content "match")
    (add-test-message session :channel "#test" :nick "bob" :content "wrong-nick")
    (add-test-message session :channel "#other" :nick "alice" :content "wrong-channel")
    (let ((msgs (read-messages session :channel "#test" :from "alice")))
      (is (= 1 (length msgs)))
      (is (string= "match" (entry-content (first msgs)))))))

(test empty-buffer-returns-nil
  "read-messages returns nil for empty buffer."
  (let ((session (make-test-session)))
    (is (null (read-messages session)))))
