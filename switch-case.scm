;; switch-case.scm — text case conversion commands for Helix.
;;
;; SPDX-License-Identifier: AGPL-3.0-or-later
;; Copyright (C) 2026 Tom Waddington
;;
;; Convert the text under each selection between UPPERCASE, lowercase,
;; aLTERNATE cASE, PascalCase, camelCase, Title Case, Sentence case, snake_case,
;; kebab-case and CONSTANT_CASE.

(require-builtin helix/core/text as text.)
(require "helix/editor.scm") ; editor-focus, editor->doc-id, editor->text
(require "helix/static.scm") ; selection / range primitives
(require "switch-case/switch-case-core.scm")

(provide
  switch-to-uppercase
  switch-to-lowercase
  switch-to-alternate-case
  switch-to-pascal-case
  switch-to-camel-case
  switch-to-title-case
  switch-to-sentence-case
  switch-to-snake-case
  switch-to-kebab-case
  switch-to-constant-case)

;;;; ---------------------------------------------------------------------------
;;;; Editor glue
;;;; ---------------------------------------------------------------------------

(define (current-rope)
  (editor->text (editor->doc-id (editor-focus))))

;; The [from, to) char range of the focused document as a string.
(define (range-text rope from to)
  (text.rope->string (text.rope->slice rope from to)))

;; An edit records what one selection range covers, what it becomes, and
;; whether the range ran backwards (its head before its anchor).
(define (edit-from e) (list-ref e 0))
(define (edit-to e) (list-ref e 1))
(define (edit-old e) (list-ref e 2))
(define (edit-new e) (list-ref e 3))
(define (edit-reversed? e) (list-ref e 4))

(define (edit-changed? e) (not (string=? (edit-old e) (edit-new e))))

(define (any-changed? edits)
  (cond
    [(null? edits) #f]
    [(edit-changed? (car edits)) #t]
    [else (any-changed? (cdr edits))]))

;; Apply `convert` (string -> string) to the text under every selection range.
;;
;; All ranges are read from the pre-edit rope first, then rewritten from the
;; highest offset down so earlier offsets stay valid. A conversion that changes
;; nothing is not written at all, so it leaves no undo step behind.
(define (switch-case convert)
  (let* ([selection (current-selection-object)]
         [rope (current-rope)]
         [edits (map (lambda (r)
                      (let* ([from (range->from r)]
                             [to (range->to r)]
                             [old (range-text rope from to)])
                        (list from to old (convert old)
                          (> (range-anchor r) (range-head r)))))
                 (selection->ranges selection))])
    (when (any-changed? edits)
      (apply-edits! edits)
      (reselect! edits (selection->primary-index selection)))))

;; Rewrite each changed edit, highest offset first, so the offsets of the ones
;; still to come stay valid.
(define (apply-edits! edits)
  (for-each
    (lambda (e)
      (when (edit-changed? e)
        (set-current-selection-object!
          (range->selection (range (edit-from e) (edit-to e))))
        (replace-selection-with (edit-new e))))
    (sort edits (lambda (a b) (> (edit-from a) (edit-from b))))))

;; How far `e` has moved: the total length change of every edit that starts
;; before it. Unchanged ranges shift too, so they are counted like the rest.
(define (delta-before e edits)
  (let loop ([es edits] [delta 0])
    (cond
      [(null? es) delta]
      [(< (edit-from (car es)) (edit-from e))
        (loop (cdr es)
          (+ delta (- (string-length (edit-new (car es)))
                    (- (edit-to (car es)) (edit-from (car es))))))]
      [else (loop (cdr es) delta)])))

;; Put the selections back over the converted regions, keeping each range's
;; direction and the primary index.
(define (reselect! edits primary)
  (let ([ranges (map (lambda (e)
                      (let* ([from (+ (edit-from e) (delta-before e edits))]
                             [to (+ from (string-length (edit-new e)))])
                        (if (edit-reversed? e)
                          (range to from)
                          (range from to))))
                 edits)])
    (when (pair? ranges)
      (set-current-selection-object! (range->selection (car ranges)))
      (for-each push-range-to-selection! (cdr ranges))
      (set-current-selection-primary-index! primary))))

;;;; ---------------------------------------------------------------------------
;;;; Commands
;;;; ---------------------------------------------------------------------------

;;@doc
;; Convert the selected text to UPPERCASE
(define (switch-to-uppercase) (switch-case to-uppercase))

;;@doc
;; Convert the selected text to lowercase
(define (switch-to-lowercase) (switch-case to-lowercase))

;;@doc
;; Flip the case of the selected text (aLTERNATE cASE)
(define (switch-to-alternate-case) (switch-case to-alternate-case))

;;@doc
;; Convert the selected text to PascalCase
(define (switch-to-pascal-case) (switch-case to-pascal-case))

;;@doc
;; Convert the selected text to camelCase
(define (switch-to-camel-case) (switch-case to-camel-case))

;;@doc
;; Convert the selected text to Title Case
(define (switch-to-title-case) (switch-case to-title-case))

;;@doc
;; Convert the selected text to Sentence case
(define (switch-to-sentence-case) (switch-case to-sentence-case))

;;@doc
;; Convert the selected text to snake_case
(define (switch-to-snake-case) (switch-case to-snake-case))

;;@doc
;; Convert the selected text to kebab-case
(define (switch-to-kebab-case) (switch-case to-kebab-case))

;;@doc
;; Convert the selected text to CONSTANT_CASE
(define (switch-to-constant-case) (switch-case to-constant-case))
