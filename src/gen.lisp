; QQQ: GENERATORS. generate grows buildings and ground in a patch, on its grid (patch.lisp), by
; campus's steps cut down (from campus/src/map/footprints.lisp, doors.lisp and
; src/enrich/ground.lisp), its rules data (*gen-params*, MASKS), and gives them back as a layer:
;   1. gates: the patch's, none :gate-apart or less from one before it
;   2. seeds: up to :buildings cells of :buildable, :bldg-spacing apart
;   3. growth: each building a recipe of :footprints (its keys over the others while it grows): a
;      stamp, one of its :shapes (campus's), laid round its seed and grown into from there a ring a
;      step, all at once; none takes a cell :bldg-gap or less from another's
;   4. cleanup: closed by :slit, opened by :facade-d, its largest piece; under :bldg-min-cells dropped
;   5. doors: :entrances a building, :entrance-w wide, those nearest a gate first; a plaza before each
;   6. paths: each plaza joined to the gates (the map's roads come in there) or a path before it, the
;      nearest first, on :walkable, :path-w wide, a step :busy-cost more on :busy (by the map's
;      roads, so a path does not run beside one)
;   7. zones: the lawn left, seeds about :zone-cells apart grown at once, each a kind of :zones
; the layer: the map's buildings mostly in the patch deleted; the patch an area of :base-surface;
; the plazas and the zones with a :surface areas; the paths roads (centre lines); the buildings
; footprints with :h (:storeys of :storey-h), :roof and :recipe. the ground is flat.
;
; MASKS, sets of cells as data (a subset of campus/src/core/mask.lisp's), a number in them a number
; or a parameter's key:
;   t, nil, a name             every cell, none, the mask the :masks parameter names so
;   (:in) (:inset r)           the patch's cells; those r or more in from its edge
;   (:map type ...)            the map's features of the types at the cell, but those it replaces
;   (:ground kind ...)         what the generator has made the cell: :lawn :bldg :plaza :path, a zone's kind
;   (:bldg n) (:other n)       building n's cells, another's
;   (:gate)                    the gates' cells
;   (:and m ...) (:or m ...) (:not m) (:near m r) (:far m r) (:erode m r) (:open m r) (:close m r)
;   (:largest m) (:chance p)   as campus's: near r or less (chebyshev), far r or more
(in-package #:teig)

(defparameter *gen-params*
  '(:masks ((:buildable (:and (:inset :edge-clear) (:not (:near (:map :building) :bldg-gap))))
             (:walkable (:or (:inset :path-inset) (:near (:gate) :path-inset)))
             (:busy (:and (:near (:map :road) :busy-d) (:not (:near (:gate) :busy-d)))))
    :gate-apart 40 :buildings (2 4) :bldg-spacing 40 :seed-tries 400 :edge-clear 6
    :bldg-gap 14 :bldg-min-cells 200 :grow-steps 200 :slit 3 :facade-d 6
    :footprints ((:row :weight 3 :shapes (:bar :l :t :z)) (:block :weight 1 :shapes (:plate)))
    :wing-d (18 24) :stamp-w (36 60) :stamp-d (26 44) :bar-len (36 70)
    :plate-w (24 40) :plate-d (20 32) :notches (0 2) :notch (4 8)
    :storeys (3 5) :storey-h 3.2 :roof :flat
    :entrances (1 2) :entrance-w 3 :door-clear 8 :plaza-d (4 8) :plaza-grow (2 5)
    :path-w 5 :path-inset 3 :path-turn 12 :path-costs (:path 1 :plaza 1 :lawn 3) :busy-d 10 :busy-cost 4
    :zone-cells 900 :zone-min-cells 40
    :zones ((:park :weight 4) (:square :weight 1 :surface :paving :when (:near (:ground :bldg) 16)))
    :base-surface :meadow :plaza-surface :paving :path-surface :paving :tol 0.6 :bldg-tol 0)
  "QQQ: a generator's parameters (GENERATORS): in cells but :storey-h, :tol and :bldg-tol (m: the
areas' and paths', the buildings' douglas-peucker); a list (lo hi) is drawn from.")

(defvar *params* nil "QQQ: the parameters a generator reads (par): a plist, the first of a key counts.")
(defvar *gen* nil "QQQ: the generator's state its masks read.")

(defun par (k)
  (let ((v (getf *params* k '%none))) (if (eq v '%none) (error "teig: no parameter ~s" k) v)))

(defstruct (gen (:constructor -gen (patch gone ground bldg)))
  "QQQ: a generator's state on the patch's grid: the map's features it replaces (a hash); ground, a
keyword a cell (:out off the patch or under a map building that stays; :lawn :bldg :plaza :path, a
zone's kind); bldg, the building's number at a cell (-1 none); its gates, buildings, plazas
((:node (i j) :cells ...) ...), paths (routes) and zones ((kind surface cells) ...)."
  patch gone ground bldg gates bldgs plazas paths zones)

(defstruct (bldg (:constructor -bldg (n at))) n at recipe params shape doors)

; MASKS -----------------------------------------------------------------------------------------

(defun on? (m i j) (= 1 (sbit m i j)))

(defun mask (form &aux (g *gen*) (p (gen-patch g)) (nx (patch-nx p)) (ny (patch-ny p)))
  "QQQ: the bit grid of the mask form (MASKS) over *gen*."
  (labels ((of (pred) (let ((m (make-array (list nx ny) :element-type 'bit :initial-element 0)))
                        (do-cells (i j nx ny) (when (funcall pred i j) (setf (sbit m i j) 1)))
                        m))
           (num (x) (if (keywordp x) (par x) x))
           (sub (f) (mask f)))
    (cond ((eq form t) (of (constantly t)))
          ((null form) (of (constantly nil)))
          ((keywordp form) (mask (second (or (assoc form (par :masks)) (error "teig: no mask ~s" form)))))
          (t (destructuring-bind (op &rest a) form
               (ecase op
                 (:in (of (lambda (i j) (= 1 (aref (patch-in p) i j)))))
                 (:inset (-erode (sub '(:in)) (num (first a))))
                 (:map (of (lambda (i j) (let ((f (aref (patch-at p) i j))) (and f (member (ft-type f) a) (not (gethash f (gen-gone g))))))))
                 (:ground (of (lambda (i j) (member (aref (gen-ground g) i j) a))))
                 (:bldg (of (lambda (i j) (= (aref (gen-bldg g) i j) (first a)))))
                 (:other (of (lambda (i j) (let ((b (aref (gen-bldg g) i j))) (and (>= b 0) (/= b (first a)))))))
                 (:gate (let ((cs (mapcar (lambda (gt) (getf gt :cell)) (gen-gates g)))) (of (lambda (i j) (member (list i j) cs :test #'equal)))))
                 (:and (if a (reduce #'bit-and (mapcar #'sub a)) (sub t)))
                 (:or (if a (reduce #'bit-ior (mapcar #'sub a)) (sub nil)))
                 (:not (bit-not (sub (first a))))
                 (:near (-dilate (sub (first a)) (num (second a))))
                 (:far (bit-not (-dilate (sub (first a)) (1- (ceiling (num (second a)))))))
                 (:erode (-erode (sub (first a)) (num (second a))))
                 (:open (let ((r (num (second a)))) (-dilate (-erode (sub (first a)) r) r)))
                 (:close (let ((r (num (second a)))) (-erode (-dilate (sub (first a)) r) r)))
                 (:largest (let ((m (sub (first a))))
                             (multiple-value-bind (ids n) (-pieces nx ny (lambda (i j) (on? m i j)))
                               (let* ((s (-sizes ids n)) (big (and (plusp n) (position (reduce #'max s) s))))
                                 (of (lambda (i j) (and big (eql (aref ids i j) big))))))))
                 (:chance (let ((q (num (first a)))) (of (lambda (i j) (declare (ignore i j)) (-chance? q)))))))))))

; 2-4. SEEDS, GROWTH, CLEANUP -------------------------------------------------------------------

(defun -seeds (ok &aux (p (gen-patch *gen*)) (n (-ri (par :buildings))) (sp (par :bldg-spacing)) seeds)
  (loop repeat (par :seed-tries)
        while (< (length seeds) n)
        do (let ((i (random (patch-nx p))) (j (random (patch-ny p))))
             (when (and (on? ok i j) (every (lambda (s) (>= (near s (list i j)) sp)) seeds))
               (push (list i j) seeds))))
  (reverse seeds))

(defun -notches (px py)
  "QQQ: :notches rectangles against the sides of a plate px by py (campus's)."
  (loop repeat (-ri (par :notches))
        collect (let* ((w (-ri (par :notch))) (d (-ri (par :notch))) (side (-pick '(:x0 :x1 :y0 :y1)))
                       (along (if (member side '(:y0 :y1)) (-ri (list 0 (- px w))) (-ri (list 0 (- py w))))))
                  (ecase side
                    (:y0 (list along 0 (+ along w) d))
                    (:y1 (list along (- py d) (+ along w) py))
                    (:x0 (list 0 along d (+ along w)))
                    (:x1 (list (- px d) along px (+ along w)))))))

(defun -wings (shape d &aux (w (-ri (par :stamp-w))) (h (-ri (par :stamp-d))))
  "QQQ: (values plus minus): rectangles (i0 j0 i1 j1) of shape and those cut from it, turned at
random (campus's)."
  (flet ((d () (+ d (-ri '(-2 2)))))
    (multiple-value-bind (rs minus)
        (ecase shape
          (:bar (list (list 0 0 (-ri (par :bar-len)) (d))))
          (:L (list (list 0 0 w (d)) (list 0 0 (d) h)))
          (:T (let ((a (d)) (b (d)))
                (list (list 0 (- h a) w h) (list (floor (- w b) 2) 0 (floor (+ w b) 2) h))))
          (:U (let* ((a (d)) (b (d)) (c (d)) (w (max w (+ b c 16))))
                (list (list 0 0 w a) (list 0 0 b h) (list (- w c) 0 w h))))
          (:H (let* ((a (d)) (b (d)) (c (d)) (w (max w (+ a b 16))))
                (list (list 0 0 a h) (list (- w b) 0 w h) (list 0 (floor (- h c) 2) w (floor (+ h c) 2)))))
          (:ring (let* ((a (d)) (b (d)) (c (d)) (e (d)) (w (max w (+ b c 20))) (h (max h (+ a e 20))))
                   (list (list 0 0 w a) (list 0 (- h e) w h) (list 0 0 b h) (list (- w c) 0 w h))))
          (:Z (let* ((a (d)) (b (d)) (c (d)) (x (-ri (list (floor w 4) (- w c (floor w 4))))))
                (list (list 0 0 (+ x c) a) (list x (- h b) w h) (list x 0 (+ x c) h))))
          (:plate (let ((px (-ri (par :plate-w))) (py (-ri (par :plate-d))))
                    (values (list (list 0 0 px py)) (-notches px py)))))
      (let ((swap (-chance? 0.5)) (fx (-chance? 0.5)) (fy (-chance? 0.5))
            (mx (reduce #'max rs :key #'third)) (my (reduce #'max rs :key #'fourth)))
        (flet ((turn (rs) (loop for (x0 y0 x1 y1) in rs
                                collect (let ((r (list (if fx (- mx x1) x0) (if fy (- my y1) y0) (if fx (- mx x0) x1) (if fy (- my y0) y1))))
                                          (if swap (list (second r) (first r) (fourth r) (third r)) r)))))
          (values (turn rs) (turn minus)))))))

(defun -in? (rs i j) (some (lambda (r) (destructuring-bind (i0 j0 i1 j1) r (and (<= i0 i) (< i i1) (<= j0 j) (< j j1)))) rs))

(defun -fill-grower (ox oy mx my in? sx sy free? take! &aux (want (make-hash-table :test #'equal)) wants front)
  "QQQ: a step thunk growing over (ox + i, oy + j) where (in? i j), from the free cell nearest (sx
sy), a ring a step; true while it grows (campus's)."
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

(defun -stamp-grower (b box free? take! &aux (d (-ri (par :wing-d))) (shape (-pick (par :shapes))) (ec (par :edge-clear)))
  "QQQ: shape laid round the seed in box (the patch's cells, i0 j0 i1 j1), grown into a ring a step
so it gives way where another building is (campus's)."
  (setf (bldg-shape b) shape)
  (multiple-value-bind (plus minus) (-wings shape d)
    (destructuring-bind ((sx sy) (i0 j0 i1 j1)) (list (bldg-at b) box)
      (let* ((mx (reduce #'max plus :key #'third)) (my (reduce #'max plus :key #'fourth))
             (ox (-clamp (- sx (floor mx 2)) (+ i0 ec) (- i1 ec mx))) (oy (-clamp (- sy (floor my 2)) (+ j0 ec) (- j1 ec my))))
        (-fill-grower ox oy mx my (lambda (x y) (and (-in? plus x y) (not (-in? minus x y)))) sx sy free? take!)))))

(defun -grow (ok &aux (g *gen*) (p (gen-patch g)) (nx (patch-nx p)) (ny (patch-ny p)) (gap (par :bldg-gap))
                      (halo (make-array (list nx ny) :element-type 'fixnum :initial-element -1)) growers)
  "QQQ: every building grown at once, a step each in turn; halo: the building within :bldg-gap of a
cell, -1 none, -2 several."
  (labels ((free? (n i j)
             (and (array-in-bounds-p ok i j) (on? ok i j)
                  (or (= (aref (gen-bldg g) i j) n) (and (eq (aref (gen-ground g) i j) :lawn) (member (aref halo i j) (list -1 n))))))
           (take! (n i j)
             (when (eq (aref (gen-ground g) i j) :lawn)
               (setf (aref (gen-ground g) i j) :bldg (aref (gen-bldg g) i j) n)
               (loop for a from (max 0 (- i gap)) to (min (1- nx) (+ i gap))
                     do (loop for c from (max 0 (- j gap)) to (min (1- ny) (+ j gap))
                              do (let ((o (aref halo a c)))
                                   (cond ((= o -1) (setf (aref halo a c) n)) ((and (>= o 0) (/= o n)) (setf (aref halo a c) -2))))))
               t)))
    (let ((box (let ((cs (loop for i below nx nconc (loop for j below ny when (= 1 (aref (patch-in p) i j)) collect (list i j)))))
                 (list (reduce #'min cs :key #'first) (reduce #'min cs :key #'second) (1+ (reduce #'max cs :key #'first)) (1+ (reduce #'max cs :key #'second))))))
      (dolist (b (gen-bldgs g))
        (let ((recipe (-weighted (par :footprints))) (n (bldg-n b)))
          (setf (bldg-recipe b) (first recipe) (bldg-params b) (append (rest recipe) *params*))
          (let ((*params* (bldg-params b)))
            (push (list b (-stamp-grower b box (lambda (i j) (free? n i j)) (lambda (i j) (take! n i j)))) growers)))))
    (setf growers (nreverse growers))
    (loop repeat (par :grow-steps)
          while growers
          do (setf growers (remove-if-not (lambda (gr) (let ((*params* (bldg-params (first gr)))) (funcall (second gr)))) (-shuffle growers))))))

(defun -clean (&aux (g *gen*) (p (gen-patch g)) (nx (patch-nx p)) (ny (patch-ny p)))
  "QQQ: each building in its recipe's parameters: its largest piece closed, opened, apart; dropped
under :bldg-min-cells."
  (dolist (b (copy-list (gen-bldgs g)))
    (let* ((*params* (bldg-params b)) (n (bldg-n b)) (k 0)
           (keep (mask `(:largest (:and (:open (:close (:bldg ,n) :slit) :facade-d) (:not (:near (:other ,n) :bldg-gap)) :buildable)))))
      (do-cells (i j nx ny)
        (cond ((and (on? keep i j) (member (aref (gen-bldg g) i j) (list -1 n)) (member (aref (gen-ground g) i j) '(:lawn :bldg)))
               (setf (aref (gen-ground g) i j) :bldg (aref (gen-bldg g) i j) n) (incf k))
              ((= (aref (gen-bldg g) i j) n) (setf (aref (gen-ground g) i j) :lawn (aref (gen-bldg g) i j) -1))))
      (when (< k (par :bldg-min-cells))
        (do-cells (i j nx ny) (when (= (aref (gen-bldg g) i j) n) (setf (aref (gen-ground g) i j) :lawn (aref (gen-bldg g) i j) -1)))
        (setf (gen-bldgs g) (remove b (gen-bldgs g)))))))

; 5. DOORS AND PLAZAS ---------------------------------------------------------------------------

(defun -door-strip (door)
  "QQQ: (values at lo hi): (at i k) the cell i across the door, k out of it (0 the facade's cell)."
  (destructuring-bind (&key at out w) door
    (destructuring-bind ((x y) (dx dy)) (list at out)
      (values (lambda (i k) (list (+ x (* i (abs dy)) (* k dx)) (+ y (* i (abs dx)) (* k dy)))) (- (floor w 2)) (- w (floor w 2))))))

(defun -doors (b &aux (g *gen*) (gr (gen-ground g)) (n (bldg-n b)) (w (par :entrance-w)) cands taken)
  "QQQ: up to :entrances doors, 4 widths apart, those nearest a gate first (campus's: near a core)."
  (flet ((own? (i j) (and (array-in-bounds-p gr i j) (= (aref (gen-bldg g) i j) n)))
         (out? (i j) (and (array-in-bounds-p gr i j) (eq (aref gr i j) :lawn)))
         (far (i j) (loop for gt in (gen-gates g) minimize (destructuring-bind (a c) (getf gt :cell) (+ (expt (- i a) 2) (expt (- j c) 2))))))
    (destructuring-bind (nx ny) (array-dimensions gr)
      (do-cells (i j nx ny)
        (when (own? i j)
          (loop for (dx dy) in *n4*
                for door = (list :at (list i j) :out (list dx dy) :w w)
                do (multiple-value-bind (at lo hi) (-door-strip door)
                     (when (loop for k from lo below hi
                                 always (and (apply #'own? (funcall at k 0)) (loop for v from 1 to (par :door-clear) always (apply #'out? (funcall at k v)))))
                       (push (list (far i j) door) cands)))))))
    (setf cands (stable-sort (nreverse cands) #'< :key #'first))
    (loop repeat (-ri (par :entrances))
          for pool = (remove-if (lambda (c) (some (lambda (tk) (< (near (getf (second c) :at) tk) (* 4 w))) taken)) cands)
          while pool
          collect (let ((door (second (-pick-top pool)))) (push (getf door :at) taken) door))))

(defun -plazas (&aux (g *gen*) (gr (gen-ground g)))
  "QQQ: a plaza before each door, its node the cell mid its far edge, where a path ends."
  (dolist (b (gen-bldgs g))
    (let ((*params* (bldg-params b)))
      (dolist (door (bldg-doors b))
        (multiple-value-bind (at lo hi) (-door-strip door)
          (let* ((grow (-ri (par :plaza-grow))) (d (-ri (par :plaza-d)))
                 (made (loop for v from 1 to d
                             nconc (loop for i from (- lo grow) below (+ hi grow)
                                         for (x y) = (funcall at i v)
                                         when (and (array-in-bounds-p gr x y) (eq (aref gr x y) :lawn))
                                           do (setf (aref gr x y) :plaza) and collect (list x y)))))
            (when made
              (let ((mid (funcall at (floor (+ lo hi) 2) d)))
                (push (list :node (first (stable-sort (copy-list made) #'< :key (lambda (c) (+ (abs (- (first c) (first mid))) (abs (- (second c) (second mid)))))))
                            :cells made)
                      (gen-plazas g)))))))))
  (setf (gen-plazas g) (nreverse (gen-plazas g))))

; 6. PATHS --------------------------------------------------------------------------------------

(defun -paths (&aux (g *gen*) (gr (gen-ground g)) (nx (array-dimension gr 0)) (ny (array-dimension gr 1))
                    (nodes (mapcar (lambda (pl) (getf pl :node)) (gen-plazas g)))
                    (net (or (mapcar (lambda (gt) (getf gt :cell)) (gen-gates g)) (and nodes (list (pop nodes)))))
                    (costs (par :path-costs)) (w (par :path-w)))
  "QQQ: the plazas joined to the gates as a tree, the nearest first (campus's step/paths, its net the
roads' cells), on :walkable, each route stamped :path-w wide on the lawn; without gates from the
first plaza."
  (loop with walk = (mask :walkable) with busy = (mask :busy) with bc = (par :busy-cost)
        for want = (remove-if (lambda (c) (member c net :test #'equal)) nodes)
        for m = (let ((m (make-array (list nx ny) :element-type 'bit :initial-element 0))) (dolist (c want m) (setf (sbit m (first c) (second c)) 1)))
        for r = (and want (route nx ny net (lambda (i j) (on? m i j)) (lambda (i j) (let ((c (and (on? walk i j) (getf costs (aref gr i j))))) (and c (if (on? busy i j) (+ c bc) c)))) (par :path-turn)))
        while r
        do (setf nodes (remove (car (last r)) want :test #'equal))
           (push r (gen-paths g))
           (let ((k0 (floor (1- w) 2)) (k1 (ceiling (1- w) 2)))
             (loop for (x y) in r
                   do (loop for a from (- x k0) to (+ x k1)
                            do (loop for c from (- y k0) to (+ y k1)
                                     when (and (array-in-bounds-p gr a c) (eq (aref gr a c) :lawn))
                                       do (setf (aref gr a c) :path) (push (list a c) net)))))
           (setf net (append r net)))
  (setf (gen-paths g) (nreverse (gen-paths g))))

; 7. ZONES --------------------------------------------------------------------------------------

(defun -zones (&aux (g *gen*) (gr (gen-ground g)) (nx (array-dimension gr 0)) (ny (array-dimension gr 1))
                    (zone (make-array (list nx ny) :element-type 'fixnum :initial-element -1)))
  "QQQ: the lawn the paths leave as zones (campus's step/zones, its fields not)."
  (flet ((lawn? (i j) (and (array-in-bounds-p gr i j) (eq (aref gr i j) :lawn))))
    (multiple-value-bind (ids n) (-pieces nx ny #'lawn?)
      (let* ((sizes (-sizes ids n)) (lo (par :zone-min-cells))
             (seeds (remove-if (lambda (c) (< (aref sizes (aref ids (first c) (second c))) lo))
                               (spread (dist nx ny #'lawn?) 2 (isqrt (par :zone-cells)))))
             (firsts (make-array n :initial-element nil)))
        ; QQQ: a piece big enough without a seed: its first cell
        (do-cells (i j nx ny) (let ((k (aref ids i j))) (when (and k (null (aref firsts k))) (setf (aref firsts k) (list i j)))))
        (dotimes (k n)
          (when (and (>= (aref sizes k) lo) (notany (lambda (c) (eql k (aref ids (first c) (second c)))) seeds))
            (setf seeds (append seeds (list (aref firsts k))))))
        (grow-fronts! (loop for c in seeds for k from 0 collect (progn (setf (aref zone (first c) (second c)) k) (list k c)))
                      (lambda (a b) (and (lawn? a b) (< (aref zone a b) 0)))
                      (lambda (k a b) (setf (aref zone a b) k)))
        (let* ((rows (par :zones)) (ms (mapcar (lambda (r) (let ((m (getf (rest r) :when))) (and m (mask m)))) rows))
               (kinds (loop for (i j) in seeds collect (-weighted (or (loop for r in rows for m in ms when (or (null m) (on? m i j)) collect r) rows))))
               (cells (make-array (length seeds) :initial-element nil)))
          (do-cells (i j nx ny) (let ((z (aref zone i j))) (when (>= z 0) (push (list i j) (aref cells z)) (setf (aref gr i j) (first (nth z kinds))))))
          (setf (gen-zones g) (loop for k in kinds for z from 0 collect (list (first k) (getf (rest k) :surface) (nreverse (aref cells z))))))))))

; THE LAYER -------------------------------------------------------------------------------------

(defun -gen-of (p &aux (nx (patch-nx p)) (ny (patch-ny p)) (at (patch-at p)) (in (patch-in p)))
  "QQQ: a generator's state on the patch p: it replaces the map's buildings half or more of whose
cells are in the patch."
  (let ((gone (make-hash-table :test #'eq)) (all (make-hash-table :test #'eq)) (inside (make-hash-table :test #'eq))
        (ground (make-array (list nx ny) :initial-element :out)) (bldg (make-array (list nx ny) :element-type 'fixnum :initial-element -1)))
    (do-cells (i j nx ny)
      (let ((f (aref at i j)))
        (when (and f (eq (ft-type f) :building)) (incf (gethash f all 0)) (when (= 1 (aref in i j)) (incf (gethash f inside 0))))))
    (maphash (lambda (f k) (when (>= (* 2 (gethash f inside 0)) k) (setf (gethash f gone) t))) all)
    (do-cells (i j nx ny)
      (let ((f (aref at i j)))
        (when (and (= 1 (aref in i j)) (not (and f (eq (ft-type f) :building) (not (gethash f gone))))) (setf (aref ground i j) :lawn))))
    (-gen p gone ground bldg)))

(defun -m (x) "QQQ: x m to the cm, a double." (/ (round (* 100 x)) 100d0))

(defun -layer-of (g f seed &aux (p (gen-patch g)) (id (ft-id f)) (tol (float (par :tol) 1d0)) (na 0) out)
  (labels ((emit (type &rest props) (push (apply #'feature type props) out))
           (loops-of (test &optional (tol tol)) (patch-loops p test :tol tol))
           (cells-of (cells) (let ((h (make-hash-table :test #'equal))) (dolist (c cells) (setf (gethash c h) t)) (lambda (i j) (gethash (list i j) h))))
           (areas (cells surface kind)
             (dolist (lps (loops-of (cells-of cells))) (emit :area :id (format nil "~a-a~d" id (incf na)) :surface surface :kind kind :loops lps)))
           (end (c) (find c (gen-gates g) :key (lambda (gt) (getf gt :cell)) :test #'equal))
           (line (r) ; QQQ: a route's centre line, out to the patch's edge at a gate
             (let ((a (end (first r))) (b (end (car (last r)))) (l (coerce (patch-line p r :tol tol) 'list)))
               (append (and a (list (getf a :x) (getf a :y))) l (and b (list (getf b :x) (getf b :y)))))))
    (dolist (gf (sort (loop for k being the hash-keys of (gen-gone g) collect k) #'string< :key #'ft-id))
      (emit :delete :id (ft-id gf)))
    (emit :area :id (format nil "~a-ground" id) :surface (par :base-surface) :kind :lawn :loops (ft-get f :loops))
    (dolist (pl (gen-plazas g)) (areas (getf pl :cells) (par :plaza-surface) :plaza))
    (loop for (kind surface cells) in (gen-zones g) when surface do (areas cells surface kind))
    (loop for r in (gen-paths g) for k from 1
          do (emit :road :id (format nil "~a-w~d" id k) :surface (par :path-surface) :kind :path :w (-m (* (par :path-w) (patch-cell p))) :line (line r)))
    (loop for b in (gen-bldgs g) for k from 1
          do (let* ((*params* (bldg-params b)) (st (-ri (par :storeys))) (n (bldg-n b)))
               (emit :building :id (format nil "~a-b~d" id k) :h (-m (* st (par :storey-h))) :roof (par :roof) :storeys st
                     :recipe (bldg-recipe b) :shape (bldg-shape b)
                     :loops (first (loops-of (lambda (i j) (= (aref (gen-bldg g) i j) n)) (float (par :bldg-tol) 1d0))))))
    (layer :generated (nreverse out) :from (list :patch id :seed seed))))

(defun generate (f features &key (seed 1) params)
  "QQQ: (values layer state): the layer (:generated, from (:patch id :seed seed)) a generator grows
in the patch feature f over features, a resolved map's (GENERATORS): its parameters params, then
f's keys, then *gen-params*; its draws from seed alone."
  (let* ((*params* (append params (ft-props f) *gen-params*))
         (*random-state* (sb-ext:seed-random-state seed))
         (p (patch f features))
         (*gen* (-gen-of p)) (g *gen*))
    (setf (gen-gates g) (let (kept) (dolist (gt (patch-gates p) (nreverse kept))
                                      (unless (some (lambda (k) (< (near (getf k :cell) (getf gt :cell)) (par :gate-apart))) kept) (push gt kept)))))
    (let ((ok (mask :buildable)))
      (setf (gen-bldgs g) (loop for s in (-seeds ok) for n from 0 collect (-bldg n s)))
      (-grow ok))
    (-clean)
    (dolist (b (gen-bldgs g)) (let ((*params* (bldg-params b))) (setf (bldg-doors b) (-doors b))))
    (-plazas) (-paths) (-zones)
    (values (-layer-of g f seed) g)))
