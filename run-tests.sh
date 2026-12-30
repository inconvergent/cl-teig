#!/bin/bash

set -e

# ./run-tests.sh [name ...]: test/<name>.lisp only, all without names
TEIG_TESTS="$*" sbcl --non-interactive \
     --eval '(unless (find-package :ql) (load "~/quicklisp/setup.lisp"))' \
     --eval '(ql:quickload :teig/tests :silent t)' \
     --eval '(handler-case (asdf:test-system :teig)
                           (error (c) (print c) (sb-ext:quit :unix-status 5)))'
