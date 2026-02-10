;;; tests/integration-tests.lisp
;;; ABOUTME: End-to-end MCP protocol integration tests

(in-package #:chatterbox/tests)

(def-suite integration-tests :description "MCP protocol integration tests")
(in-suite integration-tests)

;;; Helpers

(defun make-json-request (id method &optional params)
  "Build a JSON-RPC request string."
  (with-output-to-string (s)
    (let ((ht (make-hash-table :test #'equal)))
      (setf (gethash "jsonrpc" ht) "2.0"
            (gethash "id" ht) id
            (gethash "method" ht) method)
      (when params
        (setf (gethash "params" ht) (convert-for-json params)))
      (yason:encode ht s))))

(defun parse-json-response (json-string)
  "Parse a JSON-RPC response string to an alist."
  (yason:parse json-string :object-as :alist))

(defun send-request (input-stream output-stream id method &optional params)
  "Write a request to input-stream, read response from output-stream."
  (let ((json (make-json-request id method params)))
    (write-string json input-stream)
    (write-char #\Newline input-stream)
    (force-output input-stream)
    (parse-json-response (read-line output-stream))))

;;; JSON-RPC protocol

(test json-rpc-parse-valid-request
  "parse-message handles valid JSON-RPC request."
  (let ((req (parse-message "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"test\"}")))
    (is (= 1 (request-id req)))
    (is (string= "test" (request-method req)))))

(test json-rpc-parse-with-params
  "parse-message handles request with params."
  (let ((req (parse-message "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"test\",\"params\":{\"key\":\"val\"}}")))
    (is (string= "val" (cdr (assoc "key" (request-params req) :test #'string=))))))

(test json-rpc-reject-invalid-json
  "parse-message signals parse-error for invalid JSON."
  (signals chatterbox.conditions:parse-error
    (parse-message "not json")))

(test json-rpc-reject-missing-jsonrpc
  "parse-message signals invalid-request for missing jsonrpc field."
  (signals invalid-request
    (parse-message "{\"id\":1,\"method\":\"test\"}")))

(test json-rpc-reject-wrong-version
  "parse-message signals invalid-request for wrong version."
  (signals invalid-request
    (parse-message "{\"jsonrpc\":\"1.0\",\"id\":1,\"method\":\"test\"}")))

;;; Transport

(test transport-read-write-roundtrip
  "Messages round-trip through transport read/write."
  (let ((response (make-success-response :id 42 :result '(("key" . "value")))))
    (let ((output (make-string-output-stream)))
      (write-message response output)
      (let* ((json-line (get-output-stream-string output))
             (parsed (yason:parse json-line :object-as :alist)))
        (is (= 42 (cdr (assoc "id" parsed :test #'string=))))
        (is (string= "2.0" (cdr (assoc "jsonrpc" parsed :test #'string=))))))))

(test transport-read-skips-empty-lines
  "read-message skips empty lines."
  (let ((input (make-string-input-stream
                (format nil "~%  ~%{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"test\"}~%"))))
    (let ((req (read-message input)))
      (is (not (null req)))
      (is (= 1 (request-id req))))))

(test transport-read-returns-nil-on-eof
  "read-message returns nil on EOF."
  (let ((input (make-string-input-stream "")))
    (is (null (read-message input)))))

;;; Server request handling

(test server-initialize-response
  "Initialize returns server info and capabilities."
  (let* ((req (parse-message "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{}}"))
         (resp (chatterbox::handle-request req))
         (json (encode-response resp))
         (parsed (parse-json-response json))
         (result (cdr (assoc "result" parsed :test #'string=))))
    (is (stringp (cdr (assoc "protocolVersion" result :test #'string=))))
    (let ((info (cdr (assoc "serverInfo" result :test #'string=))))
      (is (string= "chatterbox" (cdr (assoc "name" info :test #'string=)))))))

(test server-tools-list-response
  "tools/list returns all 8 tools."
  (let* ((req (parse-message "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\",\"params\":{}}"))
         (resp (chatterbox::handle-request req))
         (json (encode-response resp))
         (parsed (parse-json-response json))
         (result (cdr (assoc "result" parsed :test #'string=)))
         (tools (cdr (assoc "tools" result :test #'string=))))
    (is (= 8 (length tools)))))

(test server-tools-call-irc-status
  "tools/call for irc-status returns status text."
  (let* ((chatterbox.session:*session* (make-irc-session))
         (req (parse-message
               "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"irc-status\",\"arguments\":{}}}"))
         (resp (chatterbox::handle-request req))
         (json (encode-response resp))
         (parsed (parse-json-response json))
         (result (cdr (assoc "result" parsed :test #'string=)))
         (content (cdr (assoc "content" result :test #'string=)))
         (text (cdr (assoc "text" (first content) :test #'string=))))
    (is (search "Connected: no" text))))

(test server-unknown-method-returns-error
  "Unknown method returns method-not-found error."
  (let* ((req (parse-message "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"bogus\",\"params\":{}}"))
         (resp (chatterbox::handle-request req))
         (json (encode-response resp))
         (parsed (parse-json-response json))
         (err (cdr (assoc "error" parsed :test #'string=))))
    (is (not (null err)))
    (is (= -32601 (cdr (assoc "code" err :test #'string=))))))

(test server-notification-returns-nil
  "Notifications (no id) return nil response."
  (let ((req (parse-message "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\",\"params\":{}}")))
    (is (null (chatterbox::handle-request req)))))

;;; Master suite

(def-suite chatterbox-tests :description "All chatterbox tests")
(in-suite chatterbox-tests)
(test run-session-tests
  (run! 'session-tests))
(test run-tools-tests
  (run! 'tools-tests))
(test run-integration-tests
  (run! 'integration-tests))
