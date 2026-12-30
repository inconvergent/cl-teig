;;;; QQQ: teig's tests: ./run-tests.sh [name ...] runs test/<name>.lisp, every file of
;;;; *test-files* without names.

(defpackage #:teig-tests (:use #:cl #:prove) (:export #:run-tests))

(in-package #:teig-tests)

(setf prove:*enable-colors* nil)

(defparameter *test-files* '("form" "resolve" "import" "patch" "gen") "QQQ: test/<name>.lisp, in order: each stage adds its own.")

(defun run-tests ()
  "QQQ: the files TEIG_TESTS names (words), else *test-files*; quits with status 7 if any fails."
  (let* ((want (remove "" (uiop:split-string (or (uiop:getenv "TEIG_TESTS") "") :separator " ") :test #'string=))
         (fails (count-if-not (lambda (f) (prove:run (asdf:system-relative-pathname :teig (format nil "test/~a.lisp" f))
                                                     :reporter :fiveam))
                              (or want *test-files*))))
    (when (plusp fails) (sb-ext:quit :unix-status 7))))
