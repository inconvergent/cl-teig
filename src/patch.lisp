; QQQ: PATCHES. a patch is a feature, (:patch :id "strip" :loops (...) [:dir a] [:cell c]): the part
; of the map a generator works in. its grid (patch) is square cells c wide (0.6 m, campus's), x along
; :dir (radians from east), else along the outline's longest edge, y to x's left; it covers the
; outline and margin cells round it. a grid is a 2d array indexed (i j), as campus's are:
;   in     1 where the cell's middle is in the patch;
;   at     the feature at the cell's middle (types in *paint-order*, the later over the earlier):
;          what is in the patch and round it;
;   gates  where the map's roads cross the patch's edge: (:cell (i j) :x x :y y :road f), the cell
;          the patch's nearest the crossing, in the order of the roads and along each.
; back to vectors: cells as loops traced on their edges, a route of cells as a line, in the map's
; frame, their corners or turns only, then those douglas-peucker keeps within tol (m).
(in-package #:teig)

(defparameter *paint-order* '(:cover :area :clear :road :building :tree)
  "QQQ: the types of feature a patch's at holds, the later over the earlier.")

(defstruct (patch (:constructor -patch))
  "QQQ: a patch's grid (PATCHES): its feature; its frame: cell (0 0)'s corner ox oy in the map's,
x's direction ux uy (y is x turned left), the cells' width; nx by ny cells; in, at and gates."
  feature (ox 0d0 :type double-float) (oy 0d0 :type double-float) (ux 1d0 :type double-float)
  (uy 0d0 :type double-float) (cell 0.6d0 :type double-float) (nx 0 :type fixnum) (ny 0 :type fixnum)
  in at gates)

(veq:fvdef -to-map (p u v)
  "QQQ: (values x y): the point u v cells along the patch p's x and y from its corner, in the map's frame."
  (let ((c (patch-cell p)) (ux (patch-ux p)) (uy (patch-uy p)))
    (veq:d2from (veq:d2from (patch-ox p) (patch-oy p) ux uy (* c u)) (- uy) ux (* c v))))

(veq:fvdef -of-map (p x y)
  "QQQ: (values u v): the map's point x y in the patch p's cells from its corner (-to-map's inverse)."
  (let ((c (patch-cell p)) (ux (patch-ux p)) (uy (patch-uy p)))
    (veq:xlet ((d2!d (d2!@- x y (patch-ox p) (patch-oy p))))
      (values (/ (veq:d2dot d ux uy) c) (/ (veq:d2cross ux uy d) c)))))

(defun patch-xy (p i j) "QQQ: (values x y): the middle of the patch p's cell (i j), in the map's frame." (-to-map p (+ i 0.5d0) (+ j 0.5d0)))
(defun patch-ij (p x y) "QQQ: (values i j): the patch p's cell the map's point x y is in, in its grid or not." (veq:mvb (u v) (-of-map p x y) (values (floor u) (floor v))))

(defun -long-edge (lp)
  "QQQ: the direction of the loop lp's longest edge, radians in (-pi/2, pi/2]."
  (let ((best -1d0) (a 0d0))
    (gmsh:do-loop-edges (lp ax ay bx by)
      (let ((l (veq:fvprogn (veq:d2dst ax ay bx by)))) (when (> l best) (setf best l a (atan (- by ay) (- bx ax))))))
    (cond ((> a (/ pi 2)) (- a pi)) ((<= a (- (/ pi 2))) (+ a pi)) (t a))))

(defun -extent (p geom)
  "QQQ: (values u0 v0 u1 v1): the least and most u v of the points of geom (dvecs) in the patch p's cells."
  (let ((u0 most-positive-double-float) (v0 most-positive-double-float) (u1 most-negative-double-float) (v1 most-negative-double-float))
    (dolist (g geom (values u0 v0 u1 v1))
      (dotimes (k (veq:d2$num g))
        (veq:mvb (u v) (veq:mvc #'-of-map p (veq:d2$ g k)) (setf u0 (min u0 u) v0 (min v0 v) u1 (max u1 u) v1 (max v1 v)))))))

(defun -box (p geom r)
  "QQQ: (values i0 j0 i1 j1): the patch p's cells within r (m) of the points of geom (dvecs), in its grid."
  (let ((rc (/ r (patch-cell p))))
    (veq:mvb (u0 v0 u1 v1) (-extent p geom)
      (values (max 0 (floor (- u0 rc))) (max 0 (floor (- v0 rc)))
              (min (1- (patch-nx p)) (floor (+ u1 rc))) (min (1- (patch-ny p)) (floor (+ v1 rc)))))))

(defun -line-dist (line x y)
  "QQQ: the distance from x y to the line (a dvec)."
  (loop for q from 1 below (veq:d2$num line) minimize (veq:mvc #'gmsh:pt/seg-dist x y (veq:d2$ line (1- q) q))))

(defun -paint (p f)
  "QQQ: the feature f in the patch p's at, where its loops hold a cell's middle or its line is within
half its :w (a cell, without) of it."
  (let* ((loops (ft-get f :loops)) (line (ft-get f :line))
         (r (if loops 0d0 (* 0.5d0 (float (ft-get f :w (patch-cell p)) 1d0)))))
    (when (or loops line)
      (multiple-value-bind (i0 j0 i1 j1) (-box p (or loops (list line)) r)
        (loop for i from i0 to i1
              do (loop for j from j0 to j1
                       do (veq:mvb (x y) (patch-xy p i j)
                            (when (if loops (gmsh:loops/inside? loops x y) (<= (-line-dist line x y) r))
                              (setf (aref (patch-at p) i j) f)))))))))

(veq:fvdef -crossing (ax ay bx by cx cy dx dy)
  "QQQ: where the segment a b crosses c d: its fraction along a b, in [0 1), and along c d in [0 1); or nil."
  (veq:xlet ((d2!e (d2!@- bx by ax ay)) (d2!g (d2!@- dx dy cx cy)) (d2!h (d2!@- cx cy ax ay)) (d!den (veq:d2cross e g)))
    (unless (zerop den)
      (let ((s (/ (veq:d2cross h g) den)) (q (/ (veq:d2cross h e) den)))
        (and (<= 0d0 s) (< s 1d0) (<= 0d0 q) (< q 1d0) s)))))

(defun -near-in (p x y)
  "QQQ: the patch p's cell (i j) in it whose middle is nearest the map's point x y, 2 cells off at most; or nil."
  (veq:mvb (u v) (-of-map p x y)
    (let ((best nil) (bd 0d0))
      (loop for i from (- (floor u) 2) to (+ (floor u) 2)
            do (loop for j from (- (floor v) 2) to (+ (floor v) 2)
                     for d = (+ (expt (- (+ i 0.5d0) u) 2) (expt (- (+ j 0.5d0) v) 2))
                     when (and (array-in-bounds-p (patch-in p) i j) (= 1 (aref (patch-in p) i j)) (or (null best) (< d bd)))
                       do (setf best (list i j) bd d)))
      best)))

(defun -crossings (line loops)
  "QQQ: ((at x y) ...): where the line crosses the loops' edges, at its distance from its start in
segments (2.5: halfway along the third), in that order."
  (let (out)
    (loop for q from 1 below (veq:d2$num line)
          do (multiple-value-bind (ax ay bx by) (veq:d2$ line (1- q) q)
               (dolist (lp loops)
                 (gmsh:do-loop-edges (lp cx cy dx dy)
                   (let ((s (-crossing ax ay bx by cx cy dx dy)))
                     (when s (push (list* (+ q -1 s) (multiple-value-list (veq:fvprogn (veq:d2lerp ax ay bx by s)))) out)))))))
    (sort out #'< :key #'first)))

(defun -gates (p features)
  "QQQ: the patch p's gates (PATCHES) of the :road features."
  (loop with loops = (ft-get (patch-feature p) :loops)
        for f in features
        when (and (eq (ft-type f) :road) (ft-get f :line))
          nconc (loop for (nil x y) in (-crossings (ft-get f :line) loops)
                      for cell = (-near-in p x y)
                      when cell collect (list :cell cell :x x :y y :road f))))

(defun patch (f features &key (margin 16) (order *paint-order*))
  "QQQ: the grid of the patch feature f (PATCHES), margin cells round its outline, with features (a
resolved map's) of the types in order put in it, the later over the earlier."
  (let* ((loops (ft-get f :loops)) (c (float (ft-get f :cell 0.6d0) 1d0))
         (a (float (ft-get f :dir (-long-edge (first loops))) 1d0))
         (p (-patch :feature f :ux (cos a) :uy (sin a) :cell c)))
    (veq:mvb (u0 v0 u1 v1) (-extent p loops) ; QQQ: cells from the map's origin, while the corner is 0 0
      (veq:mvb (x y) (-to-map p (- u0 margin) (- v0 margin)) (setf (patch-ox p) x (patch-oy p) y))
      (setf (patch-nx p) (+ (ceiling (- u1 u0)) (* 2 margin)) (patch-ny p) (+ (ceiling (- v1 v0)) (* 2 margin))))
    (let ((nx (patch-nx p)) (ny (patch-ny p)))
      (setf (patch-in p) (make-array (list nx ny) :element-type 'bit :initial-element 0)
            (patch-at p) (make-array (list nx ny) :initial-element nil))
      (dotimes (i nx) (dotimes (j ny) (veq:mvb (x y) (patch-xy p i j) (when (gmsh:loops/inside? loops x y) (setf (aref (patch-in p) i j) 1)))))
      (dolist (ty order) (dolist (g features) (when (eq (ft-type g) ty) (-paint p g))))
      (setf (patch-gates p) (-gates p features))
      p)))

; BACK TO VECTORS -------------------------------------------------------------------------------

(defun -pieces (nx ny in?)
  "QQQ: (values ids n): the 4-connected pieces of the cells (in? i j) holds for, n of them: ids a
grid of their numbers (nil off them), in the order of their first cells, i outer."
  (let ((ids (make-array (list nx ny) :initial-element nil)) (n 0))
    (dotimes (i nx (values ids n))
      (dotimes (j ny)
        (when (and (null (aref ids i j)) (funcall in? i j))
          (setf (aref ids i j) n)
          (loop with q = (list (list i j))
                while q
                do (destructuring-bind (a b) (pop q)
                     (loop for (da db) in '((1 0) (-1 0) (0 1) (0 -1))
                           for x = (+ a da) for y = (+ b db)
                           when (and (array-in-bounds-p ids x y) (null (aref ids x y)) (funcall in? x y))
                             do (setf (aref ids x y) n) (push (list x y) q))))
          (incf n))))))

(defparameter *steps* #((1 0) (0 1) (-1 0) (0 -1)) "QQQ: the four directions, each the one before turned left.")

(defun -trace (e i j d0)
  "QQQ: the loop of the corners where the edges e turn (a bit for each corner and step, each cleared
as it goes), from corner i j along step d0, turning left where it can."
  (let ((a i) (b j) (d d0) (corners nil))
    (loop do (setf (aref e a b d) 0)
             (destructuring-bind (da db) (aref *steps* d) (incf a da) (incf b db))
             (let ((nd (find-if (lambda (k) (or (= 1 (aref e a b k)) (and (= a i) (= b j) (= k d0))))
                                (list (mod (1+ d) 4) d (mod (+ d 3) 4)))))
               (unless (= nd d) (push (cons (float a 1d0) (float b 1d0)) corners))
               (setf d nd))
          until (and (= a i) (= b j) (= d d0)))
    (gmsh:loop/make (nreverse corners))))

(defun patch-loops (p in? &key (tol 0d0))
  "QQQ: the cells of the patch p that (in? i j) holds for as loops in the map's frame: for each of
their 4-connected pieces (in -pieces' order) its outline (counter-clockwise), then its holes
(clockwise). traced on the cells' edges, turning left where cells touch only at a corner (pieces
that do stay apart), each loop its corners, or those douglas-peucker keeps within tol (m)."
  (multiple-value-bind (ids n) (-pieces (patch-nx p) (patch-ny p) in?)
    (let* ((nx (patch-nx p)) (ny (patch-ny p)) (pieces (make-array n :initial-element nil))
           (e (make-array (list (1+ nx) (1+ ny) 4) :element-type 'bit :initial-element 0)))
      (flet ((in (i j) (and (< -1 i nx) (< -1 j ny) (aref ids i j))))
        (dotimes (i nx) ; QQQ: each cell's edges with no piece across, the cell on their left, at their first corner
          (dotimes (j ny)
            (when (in i j)
              (unless (in i (1- j)) (setf (aref e i j 0) 1))
              (unless (in (1+ i) j) (setf (aref e (1+ i) j 1) 1))
              (unless (in i (1+ j)) (setf (aref e (1+ i) (1+ j) 2) 1))
              (unless (in (1- i) j) (setf (aref e i (1+ j) 3) 1))))))
      (dotimes (i (1+ nx) (coerce pieces 'list))
        (dotimes (j (1+ ny))
          (dotimes (d 4)
            (when (= 1 (aref e i j d))
              (let* ((lp (-trace e i j d))
                     (lp (if (plusp tol) (gmsh:loop/pick lp (gmsh:loop/simplify lp (/ tol (patch-cell p)))) lp))
                     (lp (-dvec (loop for q below (veq:d2$num lp) nconc (multiple-value-list (veq:mvc #'-to-map p (veq:d2$ lp q)))) 3 "a loop"))
                     (k (destructuring-bind (da db) (aref *steps* d) ; QQQ: the piece on the first edge's left
                          (aref ids (if (or (< da 0) (> db 0)) (1- i) i) (if (or (< da 0) (< db 0)) (1- j) j)))))
                (if (plusp (gmsh:loop/area lp))
                    (push lp (aref pieces k)) ; QQQ: its outline first, then its holes
                    (setf (aref pieces k) (append (aref pieces k) (list lp))))))))))))

(defun -dp (pts tol)
  "QQQ: the points of pts ((x y) ...) douglas-peucker keeps within tol of the line through them, the
ends kept."
  (let ((v (coerce pts 'vector)))
    (labels ((rec (lo hi)
               (let ((bi (loop with best = tol with bi = nil
                               for k from (1+ lo) below hi
                               for d = (apply #'gmsh:pt/seg-dist (append (aref v k) (aref v lo) (aref v hi)))
                               when (> d best) do (setf best d bi k)
                               finally (return bi))))
                 (if bi (append (rec lo bi) (rest (rec bi hi))) (list (aref v lo) (aref v hi))))))
      (if (< (length v) 3) pts (rec 0 (1- (length v)))))))

(defun patch-line (p cells &key (tol 0d0))
  "QQQ: the route cells ((i j) ...) through the patch p as a line in the map's frame: the middles of
its ends and of the cells it turns at, or those douglas-peucker keeps within tol (m)."
  (let* ((v (coerce cells 'vector)) (n (length v))
         (pts (loop for k below n
                    for (i j) = (aref v k)
                    when (or (= k 0) (= k (1- n))
                             (destructuring-bind ((a b) (c d)) (list (aref v (1- k)) (aref v (1+ k))) (or (/= (- i a) (- c i)) (/= (- j b) (- d j)))))
                      collect (list (+ i 0.5d0) (+ j 0.5d0)))))
    (-dvec (loop for (u w) in (if (plusp tol) (-dp pts (/ tol (patch-cell p))) pts) nconc (multiple-value-list (-to-map p u w)))
           2 "a route")))
