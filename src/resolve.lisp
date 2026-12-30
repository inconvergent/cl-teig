; QQQ: RESOLVING. a map's layers applied in order: the site's data, the edits drawn on its sheets,
; what generators made. a feature whose id the map already has amends that feature, and a :delete
; removes it. each feature keeps the one it amended or removed as its prior, so the host still has
; what was there (stad clears the ground under a footprint that went or shrank).
(in-package #:teig)

(defun -merge (old new)
  "QQQ: the plist old with new's values for its keys, then new's other keys."
  (append (loop for (k v) on old by #'cddr nconc (list k (getf new k v)))
          (loop for (k v) on new by #'cddr unless (get-properties old (list k)) nconc (list k v))))

(defun resolve (m &key (layers t))
  "QQQ: (values features gone): the map m's features, its layers (all, or those named in the list
layers) applied in order (RESOLVING). an amended feature has the keys of both, the later's values
over the earlier's, and the layer of the later; gone has the :delete features that removed one.
features stay in the order they came, an amended one where it first was."
  (let ((cells (make-hash-table :test #'equal)) (all nil) (gone nil))
    (dolist (l (map-layers m))
      (when (or (eq layers t) (member (layer-name l) layers))
        (dolist (f (layer-features l))
          (let* ((id (ft-id f)) (cell (and id (gethash id cells))) (old (car cell)))
            (cond ((eq (ft-type f) :delete)
                   (if old
                       (progn (push (-feature :delete id (ft-props f) (ft-layer f) old) gone)
                              (setf (car cell) nil)
                              (remhash id cells))
                       (warn "teig: ~(~a~) deletes ~a, which the map has not" (layer-name l) id)))
                  (old (unless (eq (ft-type f) (ft-type old))
                         (error "teig: ~(~a~): ~a is a ~(~a~), not a ~(~a~)" (layer-name l) id (ft-type old) (ft-type f)))
                       (setf (car cell) (-feature (ft-type f) id (-merge (ft-props old) (ft-props f)) (ft-layer f) old)))
                  (t (let ((c (list f))) (when id (setf (gethash id cells) c)) (push c all))))))))
    (values (loop for c in (nreverse all) when (car c) collect (car c)) (nreverse gone))))
