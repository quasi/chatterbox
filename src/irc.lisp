;;; src/irc.lisp
;;; ABOUTME: IRC operations via birch — connect, send, read, etc.

(in-package #:chatterbox.irc)

;;; Hook registration — capture birch events into session message buffer

(defun make-event-hook (session event-type)
  "Create a hook function that buffers events of EVENT-TYPE into SESSION."
  (lambda (connection event)
    (declare (ignore connection))
    (let ((channel-obj (when (typep event 'birch:channel-event)
                         (birch:channel event)))
          (nick (when (birch::user event)
                  (birch:nick (birch::user event))))
          (message (birch:message event)))
      (buffer-message
       session
       (make-message-entry
        :timestamp (birch:received-at event)
        :channel (when channel-obj (birch:name channel-obj))
        :nick (or nick "")
        :type event-type
        :content (or message ""))))))

(defun register-hooks (connection session)
  "Register birch hooks on CONNECTION to capture events into SESSION."
  (flet ((hook (event-class name type)
           (birch:add-hook connection event-class name
                           (make-event-hook session type))))
    (hook 'birch:privmsg-event :chatterbox-privmsg :privmsg)
    (hook 'birch:notice-event  :chatterbox-notice  :notice)
    (hook 'birch:join-event    :chatterbox-join     :join)
    (hook 'birch:part-event    :chatterbox-part     :part)
    (hook 'birch:quit-event    :chatterbox-quit     :quit)
    (hook 'birch:topic-event   :chatterbox-topic    :topic)
    (hook 'birch:kick-event    :chatterbox-kick     :kick)
    (hook 'birch:nick-event    :chatterbox-nick     :nick-change)))

;;; IRC operations

(defun irc-connect (session &key host nick (port 6667) password ssl)
  "Connect to an IRC server. Starts message loop in background thread."
  (when (session-connected-p session)
    (error "Already connected. Disconnect first."))
  (let ((connection (make-instance 'birch:connection
                                   :server-host (coerce host 'simple-string)
                                   :nick (coerce nick 'simple-string)
                                   :server-port port
                                   :pass password
                                   :ssl ssl
                                   :real-name "Chatterbox IRC MCP Server"
                                   ;; Let the MCP client decide retry policy.
                                   ;; Non-zero would cause infinite loops when
                                   ;; the server rejects registration (bad nick
                                   ;; etc.) because TCP connects succeed but
                                   ;; the server immediately disconnects.
                                   ;; TODO: fix in birch — handle ERR_ERRONEUSNICKNAME
                                   :reconnect-max-attempts 0)))
    (register-hooks connection session)
    (birch:connect connection)
    ;; Work around SBCL bug: read-line on a socket fd-stream in a
    ;; background thread blocks forever instead of signaling EOF when
    ;; the remote end closes the connection.  Setting a timeout on the
    ;; underlying fd-stream causes sb-sys:io-timeout (a stream-error)
    ;; which process-message-loop already handles.
    ;; See: https://bugs.launchpad.net/sbcl/+bug/1794089
    ;;
    ;; 300s (5 minutes): IRC servers typically ping every 60-120s, so
    ;; normal idle never reaches this threshold.  30s was too short —
    ;; it fired before the server's first PING arrived, killing the
    ;; connection during ordinary quiet periods.
    (let ((underlying (flexi-streams:flexi-stream-stream
                       (birch::socket-stream connection))))
      (when (typep underlying 'sb-sys:fd-stream)
        (setf (sb-impl::fd-stream-timeout underlying) 300.0)))
    (setf (session-connection session) connection
          (session-connected-p session) t)
    ;; Capture stderr for the background thread — special variables
    ;; are thread-local in SBCL, so the thread needs its own binding.
    (let ((stderr *error-output*))
      (setf (session-thread session)
            (bt:make-thread
             (lambda ()
               (let ((*error-output* stderr))
                 (unwind-protect
                      (handler-case
                          ;; Rapid-disconnect detection: if we cycle through
                          ;; connect/disconnect 3+ times within 10 seconds,
                          ;; force-stop.  This catches registration failures
                          ;; (bad nick, banned, etc.) where TCP connects
                          ;; succeed but the server immediately kicks us.
                          ;; We use return-from rather than setting activep
                          ;; because birch:connect resets activep to T.
                          (let ((disconnect-count 0)
                                (last-disconnect 0))
                            (block message-loop
                              (handler-bind
                                  ((birch:connection-closed
                                     (lambda (c)
                                       (declare (ignore c))
                                       (let ((now (get-universal-time)))
                                         (if (< (- now last-disconnect) 10)
                                             (incf disconnect-count)
                                             (setf disconnect-count 1))
                                         (setf last-disconnect now)
                                         (when (>= disconnect-count 3)
                                           (format *error-output*
                                                   "[chatterbox] Rapid disconnect cycle detected, giving up~%")
                                           (force-output *error-output*)
                                           (return-from message-loop)))))
                                   ;; Intercept invalid-channel-name for DMs:
                                   ;; birch's make-channel rejects non-channel
                                   ;; targets (nicks).  Invoking abort makes
                                   ;; the channel slot nil, signaling a DM.
                                   (birch:invalid-channel-name
                                     (lambda (c)
                                       (declare (ignore c))
                                       (when (find-restart 'abort)
                                         (invoke-restart 'abort)))))
                                (birch:process-message-loop connection))))
                        (birch:connection-lost (c)
                          (format *error-output*
                                  "[chatterbox] Connection lost: ~A~%" c)
                          (force-output *error-output*))
                        (error (c)
                          (format *error-output*
                                  "[chatterbox] IRC thread error: ~A (~A)~%"
                                  c (type-of c))
                          (force-output *error-output*)))
                   ;; Cleanup on thread exit — always runs
                   (setf (session-connected-p session) nil))))
             :name "chatterbox-irc-loop")))
    (format nil "Connected to ~A:~D as ~A" host port nick)))

(defun irc-disconnect (session &key (message "Chatterbox signing off"))
  "Disconnect from IRC server gracefully."
  (unless (session-connected-p session)
    (return-from irc-disconnect "Not connected."))
  (let ((connection (session-connection session)))
    ;; /quit sets activep to nil, stopping the message loop
    (birch:/quit connection message)
    ;; Wait for thread to finish (with timeout)
    (when (session-thread session)
      (ignore-errors
        (bt:join-thread (session-thread session))))
    (setf (session-connection session) nil
          (session-thread session) nil
          (session-connected-p session) nil)
    "Disconnected."))

(defun irc-join (session channel &key key)
  "Join an IRC channel."
  (unless (session-connected-p session)
    (error "Not connected."))
  (birch:/join (session-connection session) channel key)
  (format nil "Joined ~A" channel))

(defun irc-part (session channel &key message)
  "Leave an IRC channel."
  (unless (session-connected-p session)
    (error "Not connected."))
  (birch:/part (session-connection session) channel message)
  (format nil "Left ~A" channel))

(defun irc-send (session target message)
  "Send a message to a channel or nick."
  (unless (session-connected-p session)
    (error "Not connected."))
  (birch:/privmsg (session-connection session) target message)
  (format nil "Message sent to ~A" target))

(defun format-timestamp (universal-time)
  "Format a universal-time as ISO 8601 string."
  (multiple-value-bind (sec min hour day month year)
      (decode-universal-time universal-time 0)
    (format nil "~4,'0D-~2,'0D-~2,'0DT~2,'0D:~2,'0D:~2,'0DZ"
            year month day hour min sec)))

(defun format-message-entry (entry)
  "Format a message-entry as an alist for JSON output."
  (let ((channel (entry-channel entry)))
    `(("timestamp" . ,(format-timestamp (entry-timestamp entry)))
      ("channel" . ,(or channel "private"))
      ("nick" . ,(entry-nick entry))
      ("type" . ,(string-downcase (symbol-name (entry-type entry))))
      ("content" . ,(entry-content entry)))))

(defun parse-since (since-string)
  "Parse a SINCE value. Accepts ISO 8601 timestamps or integer seconds ago.
   Returns a universal-time, or nil if invalid."
  (when since-string
    (handler-case
        ;; Try as integer (seconds ago)
        (let ((seconds (parse-integer since-string :junk-allowed t)))
          (when seconds
            (- (get-universal-time) seconds)))
      (error () nil))))

(defun irc-read (session &key channel from limit since)
  "Read messages from the buffer with optional filters.
   Returns formatted message list."
  (let ((since-time (when since (parse-since since))))
    (let ((messages (read-messages session
                                   :channel channel
                                   :from from
                                   :limit (or limit 50)
                                   :since since-time)))
      (if messages
          (with-output-to-string (s)
            (dolist (msg messages)
              (let ((ch (or (entry-channel msg) "private"))
                    (type (string-downcase (symbol-name (entry-type msg)))))
                (format s "[~A] ~A ~A <~A> ~A~%"
                        (format-timestamp (entry-timestamp msg))
                        ch type
                        (entry-nick msg)
                        (entry-content msg)))))
          "No messages."))))

(defun irc-who (session channel)
  "List users in a channel."
  (unless (session-connected-p session)
    (error "Not connected."))
  (let* ((connection (session-connection session))
         (channel-obj (find channel (birch:channels connection)
                            :test #'string=
                            :key #'birch:name)))
    (if channel-obj
        (let ((nicks (mapcar #'birch:nick (birch:users channel-obj))))
          (format nil "Users in ~A (~D): ~{~A~^, ~}"
                  channel (length nicks) nicks))
        (progn
          ;; Send WHO query and return what we know
          (birch:/who connection channel)
          (format nil "WHO query sent for ~A. Channel not yet tracked." channel)))))

(defun irc-status (session)
  "Return connection status information."
  (if (session-connected-p session)
      (let* ((connection (session-connection session))
             (channels (mapcar #'birch:name (birch:channels connection))))
        (format nil "Connected: yes~%Server: ~A:~D~%Nick: ~A~%Channels: ~{~A~^, ~}~%Buffer: ~D messages"
                (birch:server-host connection)
                (birch:server-port connection)
                (birch:nick connection)
                channels
                (buffer-size session)))
      (format nil "Connected: no~%Buffer: ~D messages"
              (buffer-size session))))
