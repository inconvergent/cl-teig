; QQQ: GRIDS: the tools the automata share, teig's generators and campus's, and the ops that
; combine masks (MASKS). a grid is a 2d array indexed (x y), a cell the list (x y), a bit grid one
; of bits. moved from campus/src/core/grid.lisp (2026-12-30, PLAN.md milestone 2, step 1): campus's
; layers use this package, so a change here is a change to campus too. every draw is from
; *random-state*, by veq's rnd or CL's random; a parameter's value is drawn by DRAWS.

(in-package #:teig/grid)

(defparameter *dirs* '((1 0) (0 1) (-1 0) (0 -1)) "QQQ: the four directions, turning left. a tip's heading.")
(defparameter *n4* '((1 0) (-1 0) (0 1) (0 -1)) "QQQ: the four neighbours, in the order every fill reads them.")
(defparameter *n8* (loop for dx from -1 to 1 nconc (loop for dy from -1 to 1 unless (= 0 dx dy) collect (list dx dy)))
  "QQQ: the eight neighbours.")

(defmacro do-cells ((x y nx ny) &body body)
  "QQQ: body for every cell of an nx by ny grid, x outer."
  `(loop for ,x from 0 below ,nx do (loop for ,y from 0 below ,ny do (progn ,@body))))

(defmacro do-box ((a b x y r nx ny) &body body)
  "QQQ: body for every cell (a b) within chebyshev r of (x y), clipped to nx by ny, a outer; (return v) exits."
  (let ((gx (gensym "X")) (gy (gensym "Y")) (gr (gensym "R")) (gnx (gensym "NX")) (gny (gensym "NY")))
    `(let ((,gx ,x) (,gy ,y) (,gr ,r) (,gnx ,nx) (,gny ,ny))
       (declare (fixnum ,gx ,gy ,gr ,gnx ,gny))
       (block nil
         (loop named #:box-a for ,a fixnum from (max 0 (- ,gx ,gr)) to (min (1- ,gnx) (+ ,gx ,gr))
               do (loop named #:box-b for ,b fixnum from (max 0 (- ,gy ,gr)) to (min (1- ,gny) (+ ,gy ,gr))
                        do (progn ,@body)))))))

(declaim (inline on?))
(defun on? (m x y)
  "QQQ: cell (x y) of bit grid m is set. inline and typed: the automata ask it of every cell."
  (declare (type (simple-array bit (* *)) m))
  (= 1 (sbit m x y)))

(defun bits (nx ny &optional pred &aux (m (make-array (list nx ny) :element-type 'bit :initial-element 0)))
  "QQQ: an nx by ny bit grid, set where (pred x y) holds; none set without pred."
  (when pred (do-cells (x y nx ny) (when (funcall pred x y) (setf (sbit m x y) 1))))
  m)

(defun cells-where (nx ny test)
  "QQQ: ((x y) ...) the cells (test x y) holds for, x outer."
  (loop for x from 0 below nx nconc (loop for y from 0 below ny if (funcall test x y) collect (list x y))))

(defun cells-rect (cs)
  "QQQ: (x0 y0 x1 y1) the bounding box of cells cs, [x0 x1) x [y0 y1); nil for none."
  (and cs (list (reduce #'min cs :key #'first) (reduce #'min cs :key #'second)
        (1+ (reduce #'max cs :key #'first)) (1+ (reduce #'max cs :key #'second)))))

(defun nearest (cs x y n)
  "QQQ: the first cell of cs nearest (x/n y/n), nil for none; compared scaled by n, so exact in integers."
  (let (best (bd 0))
    (dolist (c cs best)
      (let ((d (+ (expt (- (* n (first c)) x) 2) (expt (- (* n (second c)) y) 2))))
        (when (or (null best) (< d bd)) (setf best c bd d))))))

(defun cells-centre (cs)
  "QQQ: the cell of cs nearest their middle; nil for none."
  (nearest cs (reduce #'+ cs :key #'first) (reduce #'+ cs :key #'second) (max 1 (length cs))))

(defun vote (ns) "QQQ: the value most common in ns, nil when it is empty."
  (and ns (first (stable-sort (remove-duplicates ns) #'> :key (lambda (i) (count i ns))))))

(defun -runs (a b fx)
  "QQQ: ((s e) ...) the maximal runs of k in [a b) where (fx k) holds."
  (loop with s = nil
        for k from a to b
        for in? = (and (< k b) (funcall fx k))
        if (and in? (not s)) do (setf s k)
        if (and s (not in?)) collect (list s k) and do (setf s nil)))

(defun pieces (nx ny in? &optional (nbrs *n4*) &aux (id (make-array (list nx ny) :initial-element nil)) (n 0) sizes)
  "QQQ: (values ids n sizes): the pieces of (in? x y) through nbrs. ids a grid of piece numbers
(nil off them) in the order of their first cells, x outer."
  (do-cells (x y nx ny)
    (when (and (null (aref id x y)) (funcall in? x y))
      (let ((q (list (list x y))) (k 0))
        (setf (aref id x y) n)
        (loop while q
              do (destructuring-bind (cx cy) (pop q)
                   (incf k)
                   (loop for (dx dy) in nbrs
                         for ax = (+ cx dx) for ay = (+ cy dy)
                         when (and (array-in-bounds-p id ax ay) (null (aref id ax ay)) (funcall in? ax ay))
                         do (setf (aref id ax ay) n) (push (list ax ay) q))))
        (push k sizes)
        (incf n))))
  (values id n (nreverse sizes)))

(defun cell-loops (x0 y0 x1 y1 in? &optional (at (lambda (a b) (cons (float a 1d0) (float b 1d0))))
                   &aux (e (make-array (list (- x1 x0 -1) (- y1 y0 -1) 4) :element-type 'bit :initial-element 0)) loops cells)
  "QQQ: (values loops cells): the loops (gmsh's) round the cells of the window (x0 y0 x1 y1) that
(in? x y) holds for, traced on their edges with the cells on the left: outlines counter-clockwise,
holes clockwise; where cells touch only at a corner a loop turns left, so they stay apart. a loop
is (at a b) at each corner (a b) it turns at, the cell (a b)'s lower left, from the first of its
corners in order, x outer; cells has a cell on each loop's left. moved from teig's patch.lisp and
stad's outlines.lisp (2026-12-30)."
  (labels ((in (x y) (and (<= x0 x) (< x x1) (<= y0 y) (< y y1) (funcall in? x y)))
           (on? (a b d) (= 1 (aref e (- a x0) (- b y0) d)))
           (put (a b d v) (setf (aref e (- a x0) (- b y0) d) v))
           (trace-from (a b d0 &aux (a0 a) (b0 b) (d d0) corners) ; QQQ: each edge cleared as it goes
             (loop do (put a b d 0)
                      (destructuring-bind (da db) (nth d *dirs*) (incf a da) (incf b db))
                      (let ((nd (find-if (lambda (k) (or (on? a b k) (and (= a a0) (= b b0) (= k d0))))
                                         (list (mod (1+ d) 4) d (mod (+ d 3) 4)))))
                        (unless (= nd d) (push (funcall at a b) corners))
                        (setf d nd))
                   until (and (= a a0) (= b b0) (= d d0)))
             (gmsh:loop/make (nreverse corners))))
    (loop for x from x0 below x1 ; QQQ: each side with no cell across, an edge from its first corner
          do (loop for y from y0 below y1
                   when (in x y)
                     do (unless (in x (1- y)) (put x y 0 1))
                        (unless (in (1+ x) y) (put (1+ x) y 1 1))
                        (unless (in x (1+ y)) (put (1+ x) (1+ y) 2 1))
                        (unless (in (1- x) y) (put x (1+ y) 3 1))))
    (loop for a from x0 to x1
          do (loop for b from y0 to y1
                   do (dotimes (d 4)
                        (when (on? a b d)
                          (push (destructuring-bind (da db) (nth d *dirs*) (list (if (or (< da 0) (> db 0)) (1- a) a) (if (or (< da 0) (< db 0)) (1- b) b))) cells)
                          (push (trace-from a b d) loops)))))
    (values (nreverse loops) (nreverse cells))))

(defun dist (nx ny src &key (border t) label
             &aux (d (make-array (list nx ny) :initial-element nil))
                  (near (and label (make-array (list nx ny) :initial-element nil)))
                  (q (make-array (* nx ny) :element-type 'fixnum)) (n 0) (head 0))
  "QQQ: chebyshev steps from each cell to the nearest outside src (0 outside, nil for none); with border
the grid's edge is outside too. with label, (values d near), near the (label x y) it was reached from."
  (declare (fixnum nx ny n head) (type (simple-array t (* *)) d) (type (simple-array fixnum (*)) q)
           (type (or null (simple-array t (* *))) near)
           (optimize speed))
  (let ((src (coerce src 'function)))
    (do-cells (x y nx ny)
      (unless (funcall src x y)
        (setf (aref d x y) 0 (aref q n) (+ (* x ny) y))
        (when near (setf (aref near x y) (funcall label x y)))
        (incf n))))
  (when border
    (do-cells (x y nx ny)
      (when (and (null (aref d x y)) (or (= x 0) (= y 0) (= x (1- nx)) (= y (1- ny))))
        (setf (aref d x y) 1 (aref q n) (+ (* x ny) y)) (incf n))))
  ; QQQ: the box holds the cell itself, already set, so it is passed over
  (loop while (< head n)
        do (multiple-value-bind (x y) (floor (aref q head) ny)
             (declare (fixnum x y))
             (incf head)
             (let ((v (1+ (the fixnum (aref d x y)))))
               (do-box (ax ay x y 1 nx ny)
                 (when (null (aref d ax ay))
                   (setf (aref d ax ay) v (aref q n) (+ (* ax ny) ay))
                   (when near (setf (aref near ax ay) (aref near x y)))
                   (incf n))))))
  (values d near))

(defun -shuffle (l) (if (cdr l) (coerce (rnd:shuffle (coerce l 'simple-vector)) 'list) l))

(defun spread (d room apart &key max taken &aux (nx (array-dimension d 0)) (ny (array-dimension d 1))
                                                (mark (make-array (list nx ny) :element-type 'bit :initial-element 0)))
  "QQQ: ((x y) ...) cells with d (dist) room or more, apart from each other and taken: most room
first, equals shuffled, at most max."
  (flet ((take (x y) (do-box (i j x y (1- apart) nx ny) (setf (aref mark i j) 1))))
    (loop for (x y) in taken do (take x y))
    (loop for (x y) in (stable-sort (-shuffle (cells-where nx ny (lambda (x y) (let ((v (aref d x y))) (and v (>= v room))))))
                             #'> :key (lambda (p) (aref d (first p) (second p))))
          while (or (null max) (< (length out) max))
          when (zerop (aref mark x y))
            collect (list x y) into out
            and do (take x y)
          finally (return out))))

(defun -dilate (m r &aux (w (array-dimension m 0)) (h (array-dimension m 1)))
  "QQQ: bit grid m grown by chebyshev r; sliding-window counts along x then y, so as fast for any r."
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

(defun open-grid (nx ny in? r &aux (back (-dilate (-erode (bits nx ny in?) r) r)))
  "QQQ: (lambda (x y)): (in? x y) opened by r, so what is thinner than 2r + 1 is taken off."
  (lambda (x y) (on? back x y)))

(defun largest-piece (nx ny in?)
  "QQQ: (lambda (x y)): is (x y) in the largest *n4* piece of (in? x y), the first of equals?"
  (multiple-value-bind (ids n sizes) (pieces nx ny in?)
    (declare (ignore n))
    (let ((big (position (reduce #'max sizes :initial-value 0) sizes)))
      (lambda (x y) (and big (eql (aref ids x y) big))))))

(defun axis-runs (win x? in?)
  "QQQ: ((a b k) ...) maximal runs of (in? x y) in win: cells (u k) when x?, else (k u); by k, then a."
  (destructuring-bind (x0 y0 x1 y1) win
    (loop for k from (if x? y0 x0) below (if x? y1 x1)
          nconc (mapcar (lambda (r) (append r (list k)))
                        (-runs (if x? x0 y0) (if x? x1 y1) (lambda (u) (if x? (funcall in? u k) (funcall in? k u))))))))

(defun longest (xs len)
  "QQQ: the first of xs with the greatest (len x), nil for none."
  (let (best (bn 0))
    (dolist (x xs best) (let ((n (funcall len x))) (when (or (null best) (> n bn)) (setf best x bn n))))))

(defun -bit-spans (m x? &aux (nx (array-dimension m 0)) (ny (array-dimension m 1)))
  "QQQ: a vector by row (x?) or column of bit grid m: (lo . hi) round its on bits, nil for none."
  (declare (type (simple-array bit (* *)) m) (fixnum nx ny))
  (let ((v (make-array (if x? ny nx) :initial-element nil)))
    (dotimes (a (if x? ny nx) v)
      (let ((lo nil) (hi 0))
        (dotimes (u (if x? nx ny))
          (when (= 1 (if x? (sbit m u a) (sbit m a u))) (unless lo (setf lo u)) (setf hi (1+ u))))
        (when lo (setf (svref v a) (cons lo hi)))))))

(defun sweep-edges (n a0 a1 key emit &key on (dir :x))
  "QQQ: (emit at u0 u1 key) per run of equal non-nil (key u at), u in [0 n), at in [a0 a1). with on,
a bit grid, key must be nil where neither cell of an edge is on: only edges in their span are asked."
  (let ((spans (and on (-bit-spans on (eq dir :x)))))
    (loop for at from a0 below a1
          do (multiple-value-bind (lo hi)
                 (if spans
                     (let ((s0 (and (< -1 (1- at) (length spans)) (svref spans (1- at))))
                           (s1 (and (< -1 at (length spans)) (svref spans at))))
                       (if (or s0 s1)
                           (values (min (if s0 (car s0) n) (if s1 (car s1) n)) (max (if s0 (cdr s0) 0) (if s1 (cdr s1) 0)))
                           (values nil nil)))
                     (values 0 n))
               (when lo
                 (let ((cur nil) (start lo))
                   (loop for u from lo to hi
                         do (let ((k (and (< u hi) (funcall key u at))))
                              (unless (equal k cur)
                                (when cur (funcall emit at start u cur))
                                (setf cur k start u))))))))))

(defun ring-fill! (free pick set!)
  "QQQ: each cell of (funcall free) takes (pick x y) where not nil, all at once; until none does."
  (loop for changes = (loop for (x y) in (funcall free) for v = (funcall pick x y) when v collect (list x y v))
        while changes
        do (loop for (x y v) in changes do (funcall set! x y v))))

(defun absorb! (cs nbrs set! &rest tests)
  "QQQ: cells cs given to the neighbour region (nbrs) they share most sides with, of the first test
one passes; that region, or nil."
  (let ((ns (loop for (x y) in cs nconc (funcall nbrs x y))))
    (let ((to (loop for test in (or tests (list (constantly t))) thereis (vote (remove-if-not test ns)))))
      (when to (loop for (x y) in cs do (funcall set! x y to)) to))))

(defun grow-fronts! (fronts free? take!)
  "QQQ: fronts ((id (x y) ...) ...) grown a ring a step, shuffled each step, into (free? x y) cells."
  (loop while (some #'cdr fronts)
        do (dolist (f (-shuffle fronts))
             (setf (cdr f) (loop for (x y) in (cdr f)
                                 nconc (loop for (dx dy) in *n4*
                                             for a = (+ x dx) for b = (+ y dy)
                                             when (funcall free? a b)
                                               do (funcall take! (first f) a b)
                                               and collect (list a b)))))))

(defvar *route-arrays* nil
  "QQQ: route's arrays kept for reuse: ((n gen best prev nodes next g) ...) by state count n, last first.")

(defun route (w h sources target? cost turn)
  "QQQ: ((x y) ...) cheapest path from a source to a (target? x y) cell, source first; nil for none.
a step costs (cost x y) of the cell entered (nil: blocked), a turn turn more (fixnum or (turn x y)).
dial's buckets over (x y dir); a state counts this call only when its gen is the call's, so arrays
are reused. at most 2^20 cells a side and 2^31 a cost, so the arithmetic stays fixnum."
  (declare (type (integer 1 1048576) w h))
  (let* ((n (* w h 4))
         (kept (let ((a (assoc n *route-arrays*))) (when a (setf *route-arrays* (remove a *route-arrays*))) a))
         (gen (if kept (second kept) (make-array n :element-type 'fixnum :initial-element 0)))
         (g (if kept (1+ (the fixnum (seventh kept))) 1))
         (cc (make-array (* w h) :element-type '(signed-byte 32) :initial-element -1))
         (tc (make-array (* w h) :element-type '(signed-byte 32) :initial-element (if (functionp turn) 0 turn)))
         (maxt (if (functionp turn) (let ((m 0)) (do-cells (x y w h) (let ((v (funcall turn x y))) (setf (aref tc (+ (* x h) y)) v m (max m v)))) m) turn))
         (best (if kept (third kept) (make-array n :element-type 'fixnum :initial-element 0)))
         (prev (if kept (fourth kept) (make-array n :element-type 'fixnum :initial-element -1)))
         ; QQQ: the buckets' entries: a state and the entry under it, -1 at the bottom
         (nodes (if kept (fifth kept) (make-array 1024 :element-type 'fixnum)))
         (next (if kept (sixth kept) (make-array 1024 :element-type 'fixnum)))
         (used 0) (maxc 1) (pending 0) (target? (coerce target? 'function)) (cost (coerce cost 'function)))
    (declare (fixnum maxc pending maxt used g) (type (simple-array fixnum (*)) best prev gen nodes next)
             (type (simple-array (signed-byte 32) (*)) cc tc))
    (do-cells (x y w h) (let ((v (funcall cost x y))) (when v (setf (aref cc (+ (* x h) y)) v maxc (max maxc v)))))
    (let* ((k (let ((k 1)) (loop while (<= k (+ maxc maxt)) do (setf k (* 2 k))) k)) (mask (1- k))
           (heads (make-array k :element-type 'fixnum :initial-element -1)))
      (declare (fixnum k mask) (type (simple-array fixnum (*)) heads))
      (labels ((best (st) (if (= (aref gen st) g) (aref best st) most-positive-fixnum))
               (push! (st b)
                 (declare (fixnum st b))
                 (when (= used (length nodes))
                   (let ((nn (make-array (* 2 used) :element-type 'fixnum)) (nx (make-array (* 2 used) :element-type 'fixnum)))
                     (replace nn nodes) (replace nx next) (setf nodes nn next nx)))
                 (setf (aref nodes used) st (aref next used) (aref heads b) (aref heads b) used)
                 (incf used) (incf pending)))
        (declare (inline best push!))
        (dolist (s sources)
          (dotimes (d 4)
            (let ((st (+ (* 4 (+ (* (the (integer 0 1048576) (first s)) h) (the (integer 0 1048576) (second s)))) d)))
              (declare (fixnum st))
              (when (> (best st) 0) (setf (aref gen st) g (aref best st) 0 (aref prev st) -1) (push! st 0)))))
        (unwind-protect
             (loop for c of-type (integer 0 #.(expt 2 60)) from 0
                   while (plusp pending)
                   do (let ((b (logand c mask)))
                        (loop while (>= (aref heads b) 0)
                              do (let ((st (aref nodes (aref heads b))))
                                   (declare (type (integer 0 #.(expt 2 44)) st))
                                   (setf (aref heads b) (aref next (aref heads b)))
                                   (decf pending)
                                   (when (= (best st) c)
                                     (multiple-value-bind (cell d) (floor st 4)
                                       (declare (type (integer 0 #.(expt 2 42)) cell) (type (integer 0 3) d))
                                       (multiple-value-bind (x y) (floor cell h)
                                         (declare (type (integer 0 1048576) x y))
                                         (when (and (plusp c) (funcall target? x y))
                                           (return-from route
                                             (let (path) (loop for s fixnum = st then (aref prev s) while (>= s 0)
                                                               do (multiple-value-bind (cl) (floor s 4)
                                                                    (multiple-value-bind (a b) (floor cl h) (push (list a b) path))))
                                               (remove-duplicates path :test #'equal :from-end t))))
                                         ; QQQ: in the order of *dirs*, nd the direction
                                         (flet ((way (nd dx dy)
                                                  (declare (type (integer 0 3) nd) (type (integer -1 1) dx dy))
                                                  (let ((ax (+ x dx)) (ay (+ y dy)))
                                                    (declare (type (integer -1 1048577) ax ay))
                                                    (when (and (< -1 ax w) (< -1 ay h) (>= (aref cc (+ (* ax h) ay)) 0))
                                                      (let ((nc (+ c (aref cc (+ (* ax h) ay)) (if (= nd d) 0 (aref tc cell))))
                                                            (ns (+ (* 4 (+ (* ax h) ay)) nd)))
                                                        (declare (type (integer 0 #.(expt 2 61)) nc) (type (integer 0 #.(expt 2 44)) ns))
                                                        (when (< nc (best ns))
                                                          (setf (aref gen ns) g (aref best ns) nc (aref prev ns) st)
                                                          (push! ns (logand nc mask))))))))
                                           (declare (inline way))
                                           (way 0 1 0) (way 1 0 1) (way 2 -1 0) (way 3 0 -1)))))))))
          (setf *route-arrays* (cons (list n gen best prev nodes next g) (subseq *route-arrays* 0 (min 3 (length *route-arrays*))))))))
    nil))

(defun pick-top (ranked &optional (n 3))
  "QQQ: one of the first n of ranked, the best first, drawn."
  (rnd:rndget (subseq ranked 0 (min n (length ranked)))))

(defun in-rect? (r x y)
  "QQQ: is (x y) in rect r (x0 y0 x1 y1), its far edges out?"
  (destructuring-bind (x0 y0 x1 y1) r (and (<= x0 x) (< x x1) (<= y0 y) (< y y1))))

(defun grid-of (nx ny f &aux (g (make-array (list nx ny) :element-type 'fixnum)))
  "QQQ: an nx by ny fixnum grid of (f x y)."
  (do-cells (x y nx ny) (setf (aref g x y) (funcall f x y)))
  g)

(defun cell-pieces (cs &aux (in (make-hash-table :test #'equal)) (seen (make-hash-table :test #'equal)) out)
  "QQQ: ((cells ...) ...) the *n4* pieces of cells cs, in the order of their first cells."
  (dolist (c cs) (setf (gethash c in) t))
  (dolist (c cs (nreverse out))
    (unless (gethash c seen)
      (setf (gethash c seen) t)
      (let ((q (list c)) piece)
        (loop while q
              do (let ((p (pop q)))
                   (push p piece)
                   (loop for (dx dy) in *n4*
                         for n = (list (+ (first p) dx) (+ (second p) dy))
                         when (and (gethash n in) (not (gethash n seen)))
                           do (setf (gethash n seen) t) (push n q))))
        (push (nreverse piece) out)))))

(defun sliver? (cs lo)
  "QQQ: are the cells cs under lo squared, or thinner than lo either way?"
  (or (< (length cs) (* lo lo))
      (destructuring-bind (x0 y0 x1 y1) (cells-rect cs)
        (or (< (- x1 x0) lo) (< (- y1 y0) lo)))))

(defun uv->xy (x? u v)
  "QQQ: (x y) of the cell u along and v across an axis: along x when x?, else along y."
  (if x? (list u v) (list v u)))

(defun frame2 (ox oy ax ay bx by)
  "QQQ: (lambda (i j)) -> (x y): i along (ax ay) and j along (bx by) from (ox oy); integer in, integer out."
  (lambda (i j) (list (+ ox (* i ax) (* j bx)) (+ oy (* i ay) (* j by)))))

(defun edge0 (d)
  "QQQ: 1 when d < 0, else 0: where a frame of a cell's edges starts (its far edge when it runs back)."
  (if (minusp d) 1 0))

(defun axis-frame (x? line s)
  "QQQ: frame (i j) -> (x y) of the line at line along x (x?) or y: i along, j across times s."
  (if x? (frame2 0 line 1 0 0 s) (frame2 line 0 0 1 s 0)))

(defun -strip (x y dx dy)
  "QQQ: (lambda (i j)) -> (x y): i along, j out of a strip at (x y) facing (dx dy); same way from either side."
  (frame2 x y (abs dy) (abs dx) dx dy))

(defun rects (nx ny key &key (test #'eql) &aux (done (make-array (list nx ny) :element-type 'bit :initial-element 0))
                                               (ks (make-array (list nx ny))) out)
  "QQQ: ((x0 y0 x1 y1 k) ...): cells of non-nil (key x y) as rects of one value: greedy, x outer, the
longest run up y, then columns across x. key is asked once a cell."
  (declare (type (simple-array bit (* *)) done) (type (simple-array t (* *)) ks))
  (do-cells (x y nx ny) (setf (aref ks x y) (funcall key x y)))
  (flet ((free? (a b k) (and (zerop (sbit done a b)) (funcall test (aref ks a b) k))))
    (do-cells (x y nx ny)
      (when (zerop (sbit done x y))
        (let ((k (aref ks x y)))
          (when k
            (let* ((y1 (loop for b from y while (and (< b ny) (free? x b k)) finally (return b)))
                   (x1 (loop for a from (1+ x) while (and (< a nx) (loop for b from y below y1 always (free? a b k)))
                             finally (return a))))
              (loop for a from x below x1 do (loop for b from y below y1 do (setf (sbit done a b) 1)))
              (push (list x y x1 y1 k) out)))))))
  (nreverse out))

; WINDOWS AND RECTS ---------------------------------------------------------------------------
; QQQ: a window is (x0 y0 x1 y1), [x0 x1) x [y0 y1), the part of a grid a pass works in.

(defmacro -do-window ((x y win) &body body)
  `(destructuring-bind (x0 y0 x1 y1) ,win
     (loop for ,x from x0 below x1 do (loop for ,y from y0 below y1 do (progn ,@body)))))

(defun -local (win f)
  "QQQ: (values grid nx ny): the booleans (f x y) over window win, in its own frame."
  (destructuring-bind (x0 y0 x1 y1) win
    (let* ((nx (- x1 x0)) (ny (- y1 y0)) (g (make-array (list nx ny) :initial-element nil)))
      (do-cells (i j nx ny) (setf (aref g i j) (funcall f (+ x0 i) (+ y0 j))))
      (values g nx ny))))

(defun -largest-rect (nx ny good lo &aux (h (make-array nx :initial-element 0)) best (area 0))
  "QQQ: (x0 y0 x1 y1) the largest rect of (good x y), lo or more each way, nil for none; histogram and stack."
  (dotimes (y ny)
    (dotimes (x nx) (setf (aref h x) (if (funcall good x y) (1+ (aref h x)) 0)))
    (let ((stack nil))
      (loop for x from 0 to nx
            for hx = (if (< x nx) (aref h x) 0)
            do (loop while (and stack (>= (aref h (first stack)) hx))
                     do (let* ((top (pop stack)) (ht (aref h top))
                               (x0 (if stack (1+ (first stack)) 0)) (a (* ht (- x x0))))
                          (when (and (>= ht lo) (>= (- x x0) lo) (> a area)) (setf area a best (list x0 (- y ht -1) x (1+ y))))))
               (push x stack))))
  best)

(defun near (a b) (max (abs (- (first a) (first b))) (abs (- (second a) (second b)))))

(defun -perps (d) "QQQ: the two directions square to d." (if (zerop (first d)) '((1 0) (-1 0)) '((0 1) (0 -1))))

; DRAWS ---------------------------------------------------------------------------------------
; QQQ: a parameter's value is drawn from: a number, a range (lo hi), inclusive, or (:one-of a ...).
; each of them may be a parameter's key, read with *par*, the host's lookup (campus's par, teig's
; generator's). moved from campus/src/core/params.lisp (2026-12-30).

(defvar *par* (lambda (k) (error "draw: ~s is a parameter's key, and no host has bound *par*" k))
  "QQQ: the function a draw reads a parameter's key with: the host's parameter lookup.")

(defun -num (v) "QQQ: v, a number or a parameter's key (read with *par*)." (if (keywordp v) (funcall *par* v) v))
(defun -one-of? (rng) (and (consp rng) (eq (first rng) :one-of)))

(defun rf (rng &aux (rng (-num rng)))
  "QQQ: a random float in (lo hi) (lo when hi is no more), one of (:one-of ...), or the number rng."
  (cond ((numberp rng) rng)
        ((-one-of? rng) (-num (rnd:rndget (rest rng))))
        (t (let ((lo (-num (first rng))) (hi (-num (second rng)))) (if (> hi lo) (+ lo (random (float (- hi lo)))) lo)))))

(defun ri (rng &aux (rng (-num rng)))
  "QQQ: a random integer in inclusive (lo hi), one of (:one-of ...), or the number rng; rf for non-integer ends."
  (cond ((numberp rng) rng)
        ((-one-of? rng) (-num (rnd:rndget (rest rng))))
        (t (let ((lo (-num (first rng))) (hi (-num (second rng))))
             (if (and (integerp lo) (integerp hi)) (+ lo (random (max 1 (1+ (- hi lo))))) (rf (list lo hi)))))))

(defun chance? (p) "QQQ: true with chance p (a number or a parameter's key; nil is 0): one draw, always."
  (< (random 1.0) (or (-num p) 0)))

(defun weighted (xs &key (key (lambda (x) (getf (rest x) :weight 1))))
  "QQQ: one of xs, drawn by (key x); the first when they all weigh 0, nil for none."
  (let ((total (reduce #'+ xs :key key)))
    (if (plusp total)
        (let ((r (random (float total))))
          (dolist (x xs (car (last xs)))
            (when (< r (funcall key x)) (return x))
            (decf r (funcall key x))))
        (first xs))))

; STAMPS --------------------------------------------------------------------------------------
; QQQ: a footprint grower: a shape of rectangles laid round a seed and grown into from there a ring
; a step, so it gives way where another building is. a grower is a step thunk, true while it grows;
; free? and take! are the host's tests and writes at (x y). a stamp's sizes are parameters' keys
; (:stamp-w :stamp-d :bar-len :plate-w :plate-d :notches :notch :edge-clear), drawn by DRAWS.
; moved from campus/src/map/footprints.lisp (2026-12-30), and teig's copy of it gone.

(defun clamp (v lo hi) "QQQ: v in [lo hi], lo when hi is under it." (max lo (min v hi)))

(defun -in? (rs x y) (some (lambda (r) (in-rect? r x y)) rs))

(defun -notches (px py)
  "QQQ: :notches rectangles against the sides of a plate px by py."
  (loop repeat (ri :notches)
        collect (let* ((w (ri :notch)) (d (ri :notch)) (side (rnd:rndget '(:x0 :x1 :y0 :y1)))
                       (along (if (member side '(:y0 :y1)) (ri (list 0 (- px w))) (ri (list 0 (- py w))))))
                  (ecase side
                    (:y0 (list along 0 (+ along w) d))
                    (:y1 (list along (- py d) (+ along w) py))
                    (:x0 (list 0 along d (+ along w)))
                    (:x1 (list (- px d) along px (+ along w)))))))

(defun -stamp-rects (shape d &aux (w (ri :stamp-w)) (h (ri :stamp-d)))
  "QQQ: (values plus minus): rectangles (x0 y0 x1 y1) of shape, its wings d (+-2) wide, and those
cut from it, turned at random."
  (flet ((d () (+ d (ri '(-2 2)))))
    (multiple-value-bind (rs minus)
        (ecase shape
          (:bar (list (list 0 0 (ri :bar-len) (d))))
          (:L (list (list 0 0 w (d)) (list 0 0 (d) h)))
          (:T (let ((a (d)) (b (d)))
                (list (list 0 (- h a) w h) (list (floor (- w b) 2) 0 (floor (+ w b) 2) h))))
          (:U (let* ((a (d)) (b (d)) (c (d)) (w (max w (+ b c 16))))
                (list (list 0 0 w a) (list 0 0 b h) (list (- w c) 0 w h))))
          (:H (let* ((a (d)) (b (d)) (c (d)) (w (max w (+ a b 16))))
                (list (list 0 0 a h) (list (- w b) 0 w h) (list 0 (floor (- h c) 2) w (floor (+ h c) 2)))))
          (:ring (let* ((a (d)) (b (d)) (c (d)) (e (d)) (w (max w (+ b c 20))) (h (max h (+ a e 20))))
                   (list (list 0 0 w a) (list 0 (- h e) w h) (list 0 0 b h) (list (- w c) 0 w h))))
          (:Z (let* ((a (d)) (b (d)) (c (d)) (x (ri (list (floor w 4) (- w c (floor w 4))))))
                (list (list 0 0 (+ x c) a) (list x (- h b) w h) (list x 0 (+ x c) h))))
          (:plate (let ((px (ri :plate-w)) (py (ri :plate-d)))
                    (values (list (list 0 0 px py)) (-notches px py)))))
      (let ((swap (chance? 0.5)) (fx (chance? 0.5)) (fy (chance? 0.5))
            (mx (reduce #'max rs :key #'third)) (my (reduce #'max rs :key #'fourth)))
        (flet ((turn (rs) (loop for (x0 y0 x1 y1) in rs
                                collect (let ((r (list (if fx (- mx x1) x0) (if fy (- my y1) y0) (if fx (- mx x0) x1) (if fy (- my y0) y1))))
                                          (if swap (list (second r) (first r) (fourth r) (third r)) r)))))
          (values (turn rs) (turn minus)))))))

(defun fill-grower (ox oy mx my in? sx sy free? take! &aux (want (make-hash-table :test #'equal)) wants front)
  "QQQ: a grower over (ox + x, oy + y) where (in? x y), x below mx, y below my, from the free cell
nearest (sx sy)."
  (dotimes (x mx)
    (dotimes (y my)
      (when (funcall in? x y)
        (setf (gethash (list (+ ox x) (+ oy y)) want) t)
        (push (list (+ ox x) (+ oy y)) wants))))
  ; QQQ: of equals, the first, x outer
  (let ((start (first (stable-sort (loop for c in (reverse wants) when (funcall free? (first c) (second c)) collect c) #'<
                                   :key (lambda (c) (+ (abs (- (first c) sx)) (abs (- (second c) sy))))))))
    (when start
      (funcall take! (first start) (second start))
      (remhash start want)
      (setf front (list start))))
  (lambda ()
    (setf front (loop for (x y) in front
                      nconc (loop for (dx dy) in *n4*
                                  for c = (list (+ x dx) (+ y dy))
                                  when (gethash c want)
                                    do (remhash c want)
                                    and when (funcall free? (first c) (second c))
                                          collect c and do (funcall take! (first c) (second c)))))
    front))

(defun stamp-grower (shape d at box free? take! &aux (ec (-num :edge-clear)))
  "QQQ: a grower of shape (:bar :L :T :U :H :ring :Z :plate), its wings d wide, laid round at (x y)
in box (x0 y0 x1 y1), :edge-clear in from its sides. the caller draws shape and d, and keeps them."
  (multiple-value-bind (plus minus) (-stamp-rects shape d)
    (destructuring-bind ((sx sy) (x0 y0 x1 y1)) (list at box)
      (let* ((mx (reduce #'max plus :key #'third)) (my (reduce #'max plus :key #'fourth))
             (ox (clamp (- sx (floor mx 2)) (+ x0 ec) (- x1 ec mx))) (oy (clamp (- sy (floor my 2)) (+ y0 ec) (- y1 ec my))))
        (fill-grower ox oy mx my (lambda (x y) (and (-in? plus x y) (not (-in? minus x y)))) sx sy free? take!)))))

; DOORS ---------------------------------------------------------------------------------------
; QQQ: a door is (:at (x y) :out (dx dy) :w w :deep d ...): (x y) its building's cell mid door,
; (dx dy) the way out, w cells wide, its building's cells d deep behind it. the host says which
; cells are the building's (own?), which a door may open onto (out?), and how good a door's cell
; is (score, the least the best). moved from campus/src/map/doors.lisp (2026-12-30), and teig's
; copy gone.

(defun door-strip (door)
  "QQQ: (values at lo hi): (at i k) the cell i across door, k out (0 the facade cell, < 0 inside)."
  (destructuring-bind (&key at out w &allow-other-keys) door
    (values (-strip (first at) (second at) (first out) (second out)) (- (floor w 2)) (- w (floor w 2)))))

(defun door-cands (win own? out? score w &key (deep 1) (clear 1) &aux cands)
  "QQQ: ((score door clear?) ...), in window win's order: every door w wide at an own? cell, own?
deep in and out? one out across its width; clear? when out? clear out across it."
  (-do-window (x y win)
    (when (funcall own? x y)
      (loop for (dx dy) in *n4*
            for door = (list :at (list x y) :out (list dx dy) :w w :deep deep)
            when (funcall out? (+ x dx) (+ y dy))
              do (multiple-value-bind (at lo hi) (door-strip door)
                   (when (loop for i from lo below hi
                               always (and (apply out? (funcall at i 1))
                                           (loop for k downfrom 0 above (- deep) always (apply own? (funcall at i k)))))
                     (push (list (funcall score x y) door
                                 (loop for i from lo below hi always (loop for k from 1 to clear always (apply out? (funcall at i k)))))
                           cands))))))
  (nreverse cands))

(defun pick-doors (cands n &aux taken)
  "QQQ: up to n of the doors in cands ((score door ...) ...), each one of the three least scores
(pick-top) of those 4 of its widths or more from the doors before it."
  (loop repeat n
        for pool = (remove-if (lambda (c) (destructuring-bind (&key at w &allow-other-keys) (second c)
                                            (some (lambda (tk) (< (near at tk) (* 4 w))) taken)))
                              cands)
        while pool
        collect (let ((door (second (pick-top (stable-sort (copy-list pool) #'< :key #'first)))))
                  (push (getf door :at) taken)
                  door)))

; ZONES ---------------------------------------------------------------------------------------
; QQQ: the cells of (in? x y) as zones: seeds apart cells apart, most room first, and in front of
; them the first cell of each piece lo cells or more that none fell in, grown from all at once. a
; piece under lo cells is no zone. the host draws each zone's kind. moved from campus/src/enrich/
; ground.lisp's step/zones (2026-12-30), and teig's copy gone.

(defun zones (nx ny in? apart lo &aux (zone (make-array (list nx ny) :element-type 'fixnum :initial-element -1)))
  "QQQ: (values seeds cells): seeds ((x y) ...), and cells ((x y) ...) a list a seed, the zone grown
from it, x outer."
  (multiple-value-bind (ids n sizes) (pieces nx ny in?)
    (let* ((sizes (coerce sizes 'vector))
           (seeds (remove-if (lambda (c) (< (aref sizes (aref ids (first c) (second c))) lo))
                             (spread (dist nx ny in? :border nil) 2 apart)))
           (firsts (make-array n :initial-element nil)))
      (do-cells (x y nx ny) (let ((k (aref ids x y))) (when (and k (null (aref firsts k))) (setf (aref firsts k) (list x y)))))
      (dotimes (k n)
        (when (and (>= (aref sizes k) lo) (notany (lambda (c) (eql k (aref ids (first c) (second c)))) seeds))
          (push (aref firsts k) seeds)))
      (grow-fronts! (loop for (x y) in seeds for k from 0 collect (progn (setf (aref zone x y) k) (list k (list x y))))
                    (lambda (x y) (and (array-in-bounds-p zone x y) (funcall in? x y) (< (aref zone x y) 0)))
                    (lambda (k x y) (setf (aref zone x y) k)))
      (let ((cells (make-array (length seeds) :initial-element nil)))
        (do-cells (x y nx ny) (let ((k (aref zone x y))) (when (>= k 0) (push (list x y) (aref cells k)))))
        (values seeds (map 'list #'nreverse cells))))))

; MASKS ---------------------------------------------------------------------------------------
; QQQ: a mask is a set of cells written as data, evaluated into a bit grid. the ops that combine
; masks are the same for every host, so they are here: a host evaluates t, nil, a mask's name and
; its own terms (what its cells are) itself, and these through mask-op. *mask-ops* has them as
; campus's *terms* has a subject's ops, (op ((mode type name) ...) doc), so a host checks a mask
; and prints its help with them (campus's term-ops and help terms).

(defparameter *mask-ops*
  '((:and ((:rest :mask :ms)) "every one")
    (:or ((:rest :mask :ms)) "one of them")
    (:not ((:req :mask :m)) "not m")
    (:near ((:req :mask :m) (:req :num :r)) "r or less from a cell of m (chebyshev), m itself too")
    (:far ((:req :mask :m) (:req :num :r)) "r or more from every cell of m")
    (:erode ((:req :mask :m) (:req :num :r)) "m eroded by r")
    (:open ((:req :mask :m) (:req :num :r)) "erode then grow back: takes off what is thinner than 2r + 1")
    (:close ((:req :mask :m) (:req :num :r)) "grow then erode back: fills gaps narrower than 2r + 1")
    (:largest ((:req :mask :m)) "the largest connected piece of m")
    (:enclosed ((:req :mask :m)) "the pieces of m that do not touch the grid's edge")
    (:chance ((:req :num :p)) "a cell with chance p"))
  "QQQ: the ops that combine masks, mask-op's: (op ((mode type name) ...) doc), mode :req or :rest,
type :mask (a mask) or :num (a number or a parameter's key).")

(defun mask-op (op args w h sub)
  "QQQ: the w by h bit grid of the mask (op . args), op one of *mask-ops*: (sub form) is the grid of
a mask in it, the host's; a number in it a number or the host's parameter key (-num)."
  (let* ((modes (second (or (assoc op *mask-ops*) (error "mask: no op ~s" op))))
         (n (count :req modes :key #'first)) (m (first args)) (r (second args)))
    (unless (if (find :rest modes :key #'first) (>= (length args) n) (= (length args) n))
      (error "mask: ~s takes ~d arg~:p: ~s" op n (cons op args)))
    (flet ((of (pred) (bits w h pred))
           (sub (f) (funcall sub f)))
      (ecase op
        (:and (if args (reduce #'bit-and (mapcar #'sub args)) (sub t)))
        (:or (if args (reduce #'bit-ior (mapcar #'sub args)) (sub nil)))
        (:not (bit-not (sub m)))
        (:near (-dilate (sub m) (-num r)))
        ; QQQ: not less than r away: not r - 1 or less, of the whole steps under r
        (:far (bit-not (-dilate (sub m) (1- (ceiling (-num r))))))
        (:erode (-erode (sub m) (-num r)))
        (:open (let ((r (-num r))) (-dilate (-erode (sub m) r) r)))
        (:close (let ((r (-num r))) (-erode (-dilate (sub m) r) r)))
        (:largest (let ((g (sub m))) (of (largest-piece w h (lambda (x y) (on? g x y))))))
        (:enclosed (let ((g (sub m)))
                     (multiple-value-bind (ids k) (pieces w h (lambda (x y) (on? g x y)))
                       (let ((edge (make-array k :initial-element nil)))
                         (do-cells (x y w h)
                           (when (and (aref ids x y) (or (= x 0) (= y 0) (= x (1- w)) (= y (1- h))))
                             (setf (aref edge (aref ids x y)) t)))
                         (of (lambda (x y) (and (aref ids x y) (not (aref edge (aref ids x y))))))))))
        ; QQQ: one draw a cell, x outer, single floats (campus's chance?)
        (:chance (let ((p (-num (first args)))) (of (lambda (x y) (declare (ignore x y)) (chance? p)))))))))
