;;;; QQQ: patches (patch.lisp): a square patch and a turned L, their grids, what is in and round
;;;; them, their gates, and cells back to loops and lines.

(in-package #:teig-tests)

(plan 18)

(defun in-p (p) (lambda (i j) (= 1 (aref (teig:patch-in p) i j))))
(defun cells (p test) (loop for i below (teig:patch-nx p) sum (loop for j below (teig:patch-ny p) count (funcall test i j))))
(defun at-p (p f) (lambda (i j) (eq (aref (teig:patch-at p) i j) f)))
(defun near (a b &optional (e 1d-9)) (< (abs (- a b)) e))
(defun pts (lp) (loop for k below (length lp) by 2 collect (list (aref lp k) (aref lp (1+ k)))))
(defun shape (pieces) "the number of points of each loop of each piece" (mapcar (lambda (ls) (mapcar (lambda (lp) (/ (length lp) 2)) ls)) pieces))
(defun xy (p i j) (multiple-value-list (teig:patch-xy p i j)))

; QQQ: a 6 m square with 5 cells round it (its corner at -3 -3); a road across it, one outside it,
; a building outside it
(let* ((road (teig:feature :road :id "r1" :w 1.4 :line '(-5 3.1 11 3.1)))
       (b (teig:feature :building :id "b" :loops '((6.6 0.6 8.4 0.6 8.4 1.8 6.6 1.8))))
       (p (teig:patch (teig:feature :patch :id "sq" :loops '((0 0 6 0 6 6 0 6)))
                      (list road (teig:feature :road :id "r2" :w 1 :line '(-5 8 11 8)) b) :margin 5)))
  (is (list (teig:patch-cell p) (cells p (in-p p))) '(0.6d0 100) "a square: 0.6 m cells, 10 by 10 in it")
  (ok (every #'near (xy p 5 5) '(0.3d0 0.3d0)) "its cell (5 5)'s middle is 0.3 m in from its corner")
  (is (multiple-value-list (teig:patch-ij p 0.3d0 0.3d0)) '(5 5) "the map's point there is in that cell")
  (is (cells p (at-p p road)) (* 2 (teig:patch-nx p)) "the road: the cells within half its w, two rows across the grid")
  (is (list (cells p (at-p p b)) (cells p (lambda (i j) (and (funcall (at-p p b) i j) (funcall (in-p p) i j))))) '(6 0)
      "the building: the 6 cells it holds the middles of, none in the patch")
  (is (mapcar (lambda (g) (list (getf g :cell) (getf g :x) (teig:ft-id (getf g :road)))) (teig:patch-gates p)) '(((5 10) 0d0 "r1") ((14 10) 6d0 "r1"))
      "gates where the road crosses the edge, in its order, at the patch's cells nearest; none of the road outside")
  (let ((ls (teig:patch-loops p (in-p p))))
    (is (list (shape ls) (gmsh:loop/area (first (first ls)))) '(((4)) 36d0) :test (lambda (a b) (and (equal (first a) (first b)) (near (second a) (second b))))
        "the patch's cells as loops: one outline, 4 corners, 36 m2"))
  (let ((ls (teig:patch-loops p (lambda (i j) (and (<= 2 i 5) (<= 2 j 5) (not (and (<= 3 i 4) (<= 3 j 4)))))))) ; QQQ: a ring of cells
    (is (shape ls) '((4 4)) "a ring: its outline, then its hole")
    (ok (and (near (gmsh:loop/area (first (first ls))) 5.76d0) (near (gmsh:loop/area (second (first ls))) -1.44d0)) "the outline counter-clockwise, the hole clockwise"))
  (is (shape (teig:patch-loops p (lambda (i j) (member (list i j) '((2 2) (3 3) (7 2) (8 2)) :test #'equal)))) '((4) (4) (4))
      "pieces touching at a corner stay apart; a piece's cells in a row make one loop")
  (let ((stair (lambda (i j) (and (<= 5 i 14) (<= 5 j) (< j i))))) ; QQQ: a triangle of cells, its long side a stair
    (is (list (shape (teig:patch-loops p stair)) (shape (teig:patch-loops p stair :tol 0.6d0))) '(((20)) ((3)))
        "a stair's every corner, or within a cell of it its three"))
  (multiple-value-bind (ls cs) (teig/grid:cell-loops 3 4 6 9 (constantly t))
    (is (list (pts (first ls)) cs) '(((6d0 4d0) (6d0 9d0) (3d0 9d0) (3d0 4d0)) ((3 4)))
        "loops in a window: cut by it, in the grid's frame from its first corner, a cell on the left"))
  (is (list (pts (teig:patch-line p (loop for i from 2 to 14 collect (list i 10))))
            (pts (teig:patch-line p (append (loop for j from 2 to 8 collect (list 2 j)) (loop for i from 3 to 9 collect (list i 8))))))
      (list (list (xy p 2 10) (xy p 14 10)) (list (xy p 2 2) (xy p 2 8) (xy p 9 8)))
      "a route as a line: its ends and turns")
  (is (length (teig:patch-line p (loop for k from 0 below 16 collect (list (+ 2 (floor k 2)) (+ 2 (floor (1+ k) 2)))) :tol 0.6d0)) 4
      "a stair route within a cell: its ends"))

; QQQ: an L of 0.6 m multiples, turned 30 degrees and moved to 100 50
(let* ((a (/ pi 6))
       (l (loop for (x y) on '(0 0 12 0 12 3.6 3.6 3.6 3.6 9 0 9) by #'cddr
                collect (list (+ 100 (- (* x (cos a)) (* y (sin a)))) (+ 50 (* x (sin a)) (* y (cos a))))))
       (p (teig:patch (teig:feature :patch :id "l" :loops (list (apply #'append l))) nil)))
  (ok (every #'near (mapcar #'- (xy p 1 0) (xy p 0 0)) (list (* 0.6d0 (cos a)) (* 0.6d0 (sin a)))) "a turned L: x along its longest edge")
  (is (cells p (in-p p)) 174 "174 cells in it, its 62.64 m2")
  (let ((ls (teig:patch-loops p (in-p p))))
    (ok (and (equal (shape ls) '((6))) (near (gmsh:loop/area (first (first ls))) 62.64d0 1d-6)
             (every (lambda (q) (some (lambda (c) (every (lambda (u v) (near u v 1d-6)) q c)) l)) (pts (first (first ls)))))
        "its cells as a loop: the L again, its 6 corners"))
  (let ((q (teig:patch (teig:feature :patch :loops (list (apply #'append l)) :dir 0.5) nil)))
    (ok (every #'near (mapcar #'- (xy q 1 0) (xy q 0 0)) (list (* 0.6d0 (cos 0.5d0)) (* 0.6d0 (sin 0.5d0)))) "or along its :dir")))

(finalize)
