; QQQ: GRIDS: the tools campus's automata share, for a patch's 2d arrays indexed (i j) (from
; campus/src/core/grid.lisp, as there but where it says): bit grids grown and eroded (chebyshev),
; the steps to the nearest cell outside a set, cells spread apart, fronts grown at once, the
; cheapest route; and draws from *random-state*. campus may take them from here once the
; generators work (PLAN.md, open question 3).
(in-package #:teig)

(defparameter *n4* '((1 0) (-1 0) (0 1) (0 -1)) "QQQ: the four neighbours, in the order every fill reads them.")

(defmacro do-cells ((i j nx ny) &body body)
  "QQQ: body for every cell of an nx by ny grid, i outer."
  `(dotimes (,i ,nx) (dotimes (,j ,ny) ,@body)))

(defun near (a b) "QQQ: the chebyshev distance between the cells a and b." (max (abs (- (first a) (first b))) (abs (- (second a) (second b)))))
(defun -clamp (v lo hi) "QQQ: v in [lo hi], lo when hi is under it." (max lo (min v hi)))

; DRAWS -----------------------------------------------------------------------------------------

(defun -ri (v) "QQQ: v, or drawn from [lo hi] when it is a list (lo hi), lo when hi is under it." (if (consp v) (+ (first v) (random (max 1 (1+ (- (second v) (first v)))))) v))
(defun -chance? (p) (< (random 1d0) p))
(defun -pick (xs) (nth (random (length xs)) xs))
(defun -pick-top (ranked &optional (n 3)) "QQQ: one of the first n of ranked, drawn." (-pick (subseq ranked 0 (min n (length ranked)))))

(defun -shuffle (xs)
  (let ((v (coerce xs 'vector)))
    (loop for k from (1- (length v)) downto 1 do (rotatef (aref v k) (aref v (random (1+ k)))))
    (coerce v 'list)))

(defun -weighted (rows)
  "QQQ: one of rows (name . plist), drawn by their :weight (1 without)."
  (let ((r (random (float (reduce #'+ rows :key (lambda (row) (getf (rest row) :weight 1))) 1d0))))
    (or (find-if (lambda (row) (minusp (decf r (getf (rest row) :weight 1)))) rows) (car (last rows)))))

; BIT GRIDS -------------------------------------------------------------------------------------

(defun -dilate (m r &aux (w (array-dimension m 0)) (h (array-dimension m 1)))
  "QQQ: bit grid m grown by chebyshev r; sliding-window counts along i then j, so as fast for any r."
  (declare (type (simple-array bit (* *)) m) (fixnum w h))
  (let ((r (floor r)) (out (make-array (list w h) :element-type 'bit :initial-element 0)))
    (declare (type (simple-array bit (* *)) out))
    (when (minusp r) (return-from -dilate out))
    (let ((r (min r (max w h))) (a (make-array (list w h) :element-type 'bit :initial-element 0)))
      (declare (fixnum r) (type (simple-array bit (* *)) a) (optimize speed))
      ; QQQ: a window [u - r, u + r] slid along u: its count with u + r in, u - r - 1 out
      (macrolet ((pass (from to n other at)
                   `(dotimes (v ,other)
                      (let ((k 0)) (declare (fixnum k))
                        (dotimes (u (min r ,n)) (incf k (sbit ,from ,@at)))
                        (dotimes (u ,n)
                          (let ((i (+ u r)) (o (- u r 1))) (declare (fixnum i o))
                            (when (< i ,n) (let ((u i)) (incf k (sbit ,from ,@at))))
                            (when (>= o 0) (let ((u o)) (decf k (sbit ,from ,@at)))))
                          (when (plusp k) (setf (sbit ,to ,@at) 1)))))))
        (pass m a w h (u v))
        (pass a out h w (v u))))
    out))

(defun -erode (m r)
  "QQQ: bit grid m eroded by r: m less what is r or less from a cell not of m (-dilate)."
  (bit-and m (bit-not (-dilate (bit-not m) r))))

(defun -sizes (ids n)
  "QQQ: the cells of each of n pieces of ids (-pieces'), a vector."
  (let ((s (make-array n :initial-element 0)))
    (destructuring-bind (nx ny) (array-dimensions ids) (do-cells (i j nx ny) (let ((k (aref ids i j))) (when k (incf (aref s k))))))
    s))

; SPREADING AND GROWING -------------------------------------------------------------------------

(defun dist (nx ny src)
  "QQQ: chebyshev steps from each cell to the nearest outside src (0 outside, nil for none); the
grid's edge is not outside (campus's :border nil, its label not)."
  (let ((d (make-array (list nx ny) :initial-element nil)) (q (make-array (* nx ny) :element-type 'fixnum)) (n 0) (head 0))
    (do-cells (x y nx ny) (unless (funcall src x y) (setf (aref d x y) 0 (aref q n) (+ (* x ny) y)) (incf n)))
    (loop while (< head n)
          do (multiple-value-bind (x y) (floor (aref q head) ny)
               (incf head)
               (let ((v (1+ (aref d x y))))
                 (loop for a from (max 0 (1- x)) to (min (1- nx) (1+ x))
                       do (loop for b from (max 0 (1- y)) to (min (1- ny) (1+ y))
                                when (null (aref d a b)) do (setf (aref d a b) v (aref q n) (+ (* a ny) b)) (incf n))))))
    d))

(defun spread (d room apart &aux (nx (array-dimension d 0)) (ny (array-dimension d 1))
                                 (mark (make-array (list nx ny) :element-type 'bit :initial-element 0)))
  "QQQ: ((i j) ...) cells with d (dist) room or more, apart from each other: most room first,
equals shuffled."
  (loop for (x y) in (stable-sort (-shuffle (loop for x below nx nconc (loop for y below ny for v = (aref d x y) when (and v (>= v room)) collect (list x y))))
                                  #'> :key (lambda (c) (aref d (first c) (second c))))
        when (zerop (aref mark x y))
          collect (list x y)
          and do (loop for a from (max 0 (- x apart -1)) to (min (1- nx) (+ x apart -1))
                       do (loop for b from (max 0 (- y apart -1)) to (min (1- ny) (+ y apart -1)) do (setf (aref mark a b) 1)))))

(defun grow-fronts! (fronts free? take!)
  "QQQ: fronts ((id (i j) ...) ...) grown a ring a step, shuffled each step, into (free? i j) cells."
  (loop while (some #'cdr fronts)
        do (dolist (f (-shuffle fronts))
             (setf (cdr f) (loop for (x y) in (cdr f)
                                 nconc (loop for (dx dy) in *n4*
                                             for a = (+ x dx) for b = (+ y dy)
                                             when (funcall free? a b)
                                               do (funcall take! (first f) a b)
                                               and collect (list a b)))))))

(defun route (nx ny sources target? cost turn)
  "QQQ: ((i j) ...) the cheapest path from a source to a cell (target? i j) holds for, a step at
least, the source first; nil for none. a step costs (cost i j) of the cell entered (nil: blocked),
a turn turn more: dijkstra over (i j direction) with dial's buckets (campus's, its arrays not kept
and turn one number)."
  (let* ((best (make-array (* nx ny 4) :element-type 'fixnum :initial-element most-positive-fixnum))
         (prev (make-array (* nx ny 4) :element-type 'fixnum :initial-element -1))
         (cc (make-array (* nx ny) :element-type 'fixnum :initial-element -1)) (maxc 1))
    (do-cells (i j nx ny) (let ((v (funcall cost i j))) (when v (setf (aref cc (+ (* i ny) j)) v maxc (max maxc v)))))
    (let* ((k (+ maxc turn 1)) (heads (make-array k :initial-element nil)) (pending 0))
      (flet ((put (st c) (setf (aref best st) c) (push st (aref heads (mod c k))) (incf pending)))
        (dolist (s sources) (dotimes (d 4) (let ((st (+ (* 4 (+ (* (first s) ny) (second s))) d))) (when (plusp (aref best st)) (put st 0)))))
        (loop for c from 0 while (plusp pending)
              do (loop for st = (pop (aref heads (mod c k))) while st
                       do (decf pending)
                          (when (= (aref best st) c)
                            (multiple-value-bind (cell d) (floor st 4)
                              (multiple-value-bind (i j) (floor cell ny)
                                (when (and (plusp c) (funcall target? i j))
                                  (return-from route
                                    (let (path)
                                      (loop for s = st then (aref prev s) while (>= s 0) do (push (multiple-value-list (floor (floor s 4) ny)) path))
                                      (remove-duplicates path :test #'equal :from-end t))))
                                (loop for nd below 4
                                      for (di dj) = (aref *steps* nd)
                                      for a = (+ i di) for b = (+ j dj)
                                      when (and (< -1 a nx) (< -1 b ny) (>= (aref cc (+ (* a ny) b)) 0))
                                        do (let ((nc (+ c (aref cc (+ (* a ny) b)) (if (= nd d) 0 turn))) (ns (+ (* 4 (+ (* a ny) b)) nd)))
                                             (when (< nc (aref best ns)) (setf (aref prev ns) st) (put ns nc)))))))))))
    nil))
