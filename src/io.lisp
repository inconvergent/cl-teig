; QQQ: READ AND WRITE. a map file is read as data: nothing is evaluated (# is no macro character)
; and the only symbols are keywords (a bare word reads as one); what it holds is checked to be
; keywords, strings, reals and proper lists. it is written a feature a line, so a diff shows
; features, and what is written reads back to the same map and writes the same text.
(in-package #:teig)

(defvar *data-readtable* (let ((rt (copy-readtable nil))) (set-syntax-from-char #\# #\a rt) rt)
  "QQQ: the standard readtable, # a constituent: no #. #S #+ and the like.")

(defun -data? (x)
  "QQQ: x is data: a keyword, a string, a real, or a proper list of these."
  (typecase x
    (null t)
    (cons (loop for c on x always (and (listp (cdr c)) (-data? (car c)))))
    ((or keyword string real) t)))

(defun -split (xs what)
  "QQQ: (values plist lists): the keys in xs with the values after them, and its lists, in order;
what says whose."
  (let ((keys nil) (lists nil))
    (loop while xs
          do (let ((x (pop xs)))
               (cond ((keywordp x) (unless xs (error "teig: ~a: ~s has no value" what x)) (push x keys) (push (pop xs) keys))
                     ((consp x) (push x lists))
                     (t (error "teig: ~a: ~s is neither a key nor a list" what x)))))
    (values (nreverse keys) (nreverse lists))))

(defun parse-map (form)
  "QQQ: the map (a tmap) of form, the map form's data (form.lisp)."
  (unless (and (consp form) (eq (car form) :map)) (error "teig: a map is (:map ...), not ~s" (if (consp form) (car form) form)))
  (multiple-value-bind (header layers) (-split (cdr form) "the map")
    (apply #'tmap (loop for l in layers
                        collect (destructuring-bind (head &optional name &rest more) l
                                  (unless (and (eq head :layer) (keywordp name)) (error "teig: not a layer, (:layer NAME ...): ~s" (list head name)))
                                  (multiple-value-bind (props features) (-split more name)
                                    (apply #'layer name (mapcar (lambda (f) (apply #'feature f)) features) props))))
           header)))

(defun read-map (in)
  "QQQ: the map read from in, a stream or a file's path (READ AND WRITE)."
  (if (streamp in)
      (let ((form (with-standard-io-syntax
                    (let ((*readtable* *data-readtable*) (*package* (find-package :keyword))
                          (*read-eval* nil) (*read-default-float-format* 'double-float))
                      (read in)))))
        (unless (-data? form) (error "teig: a map holds keywords, strings, numbers and lists only"))
        (parse-map form))
      (with-open-file (s in :external-format :utf-8) (read-map s))))

(defun -cm (x s)
  "QQQ: x (m) written to the stream s to the cm, no trailing zeros: 870.55, 870.5, 870."
  (let ((c (round (* x 100))))
    (multiple-value-bind (m r) (floor (abs c) 100)
      (format s "~:[~;-~]~d" (minusp c) m)
      (cond ((zerop r))
            ((zerop (mod r 10)) (format s ".~d" (floor r 10)))
            (t (format s ".~2,'0d" r))))))

(defun -put (x s)
  "QQQ: x written to the stream s as data, a dvec's numbers to the cm."
  (typecase x
    (null (write-string "()" s))
    (veq:dvec (write-char #\( s) (dotimes (k (length x)) (when (plusp k) (write-char #\Space s)) (-cm (aref x k) s)) (write-char #\) s))
    (cons (write-char #\( s) (loop for (y . more) on x do (-put y s) (when more (write-char #\Space s))) (write-char #\) s))
    (t (prin1 x s))))

(defun write-map (m &optional (s *standard-output*))
  "QQQ: the map m written to the stream s (READ AND WRITE): the header on the first line, then each
layer's keys on a line of their own, then its features, one a line."
  (with-standard-io-syntax
    (let ((*print-case* :downcase) (*print-pretty* nil) (*print-readably* nil) (*read-default-float-format* 'double-float))
      (flet ((plist (p) (loop for (k v) on p by #'cddr do (write-char #\Space s) (-put k s) (write-char #\Space s) (-put v s))))
        (write-string "(:map" s)
        (plist (map-header m))
        (dolist (l (map-layers m))
          (format s "~% (:layer ~(~s~)" (layer-name l))
          (plist (layer-props l))
          (dolist (f (layer-features l))
            (format s "~%  (~(~s~)" (ft-type f))
            (plist (when (ft-id f) (list :id (ft-id f))))
            (plist (ft-props f))
            (write-char #\) s))
          (write-char #\) s))
        (format s ")~%"))))
  m)
