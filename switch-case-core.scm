;; switch-case-core.scm — case conversion, string to string.
;;
;; SPDX-License-Identifier: AGPL-3.0-or-later
;; Copyright (C) 2026 Tom Waddington
;;
;; No editor dependencies, so the conversions load and can be tested under the
;; bare `steel` CLI. The Helix commands are in switch-case.scm.
;;
;; Word boundaries come from separators and from the case transitions inside a
;; run of letters, so any input style converts to any other.

(provide
  to-uppercase
  to-lowercase
  to-alternate-case
  to-pascal-case
  to-camel-case
  to-title-case
  to-sentence-case
  to-snake-case
  to-kebab-case
  to-constant-case)

;;;; ---------------------------------------------------------------------------
;;;; Character classification
;;;;
;;;; Steel only exposes char-upcase / char-downcase / char-digit?, so the
;;;; case predicates are derived: a character is upper-case if down-casing it
;;;; changes it, and lower-case if up-casing it changes it.
;;;; ---------------------------------------------------------------------------

(define (char-upper? c) (not (char=? c (char-downcase c))))
(define (char-lower? c) (not (char=? c (char-upcase c))))
(define (alphanumeric? c) (or (char-digit? c) (char-upper? c) (char-lower? c)))

;; ' and ’ are considered part of a word-separator?
(define (apostrophe? c) (or (char=? c #\') (char=? c #\’)))

;; Anything that is neither part of a word nor an apostrophe breaks words.
(define (separator? c) (not (or (alphanumeric? c) (apostrophe? c))))

;; The separators that stand in for a space when Title or Sentence case
;; re-tokenises. Other punctuation is emitted where it was found.
(define (word-separator? c)
  (or (char-whitespace? c) (char=? c #\_) (char=? c #\-)))

;; A word boundary at `current`: an upper-case character that either follows a
;; non-upper-case one ("helloWorld", "parse2Json"), or ends an acronym because
;; the next character is lower-case ("HTTPServer" splits before the S).
;;
;; `prev` is the previous character of the current word, not of the string: it
;; is #f at a word start, and an apostrophe leaves it alone.
(define (boundary? prev current next)
  (and prev
    (char-upper? current)
    (or (not (char-upper? prev))
      (and next (char-lower? next)))))

;;;; ---------------------------------------------------------------------------
;;;; Word splitting
;;;; ---------------------------------------------------------------------------

;; Split a character list into words. Separators are dropped, apostrophes are
;; dropped without breaking the word, and a new word starts at every boundary?.
;;
;;   "fooBar"      -> ("foo" "Bar")
;;   "HTTPServer"  -> ("HTTP" "Server")
;;   "user's_name" -> ("users" "name")
(define (words chars)
  ;; `word` accumulates in reverse, so (car word) is the preceding character.
  (let loop ([cs chars] [word '()] [acc '()])
    (define (flush)
      (if (null? word) acc (cons (list->string (reverse word)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(apostrophe? (car cs)) (loop (cdr cs) word acc)]
      [(separator? (car cs)) (loop (cdr cs) '() (flush))]
      [(and (pair? word)
          (boundary? (car word) (car cs) (and (pair? (cdr cs)) (cadr cs))))
        (loop (cdr cs) (list (car cs)) (flush))]
      [else (loop (cdr cs) (cons (car cs) word) acc)])))

(define (capitalize w)
  (string-append (string (char-upcase (string-ref w 0)))
    (string-downcase (substring w 1 (string-length w)))))

;; Join the words with `sep`, folding each with `fold`.
(define (delimited sep fold)
  (lambda (ws) (string-join (map fold ws) sep)))

;; Butt the words together, capitalising all but the first, which gets `fold-first`.
(define (butted fold-first)
  (lambda (ws)
    (if (null? ws)
      ""
      (apply string-append (cons (fold-first (car ws)) (map capitalize (cdr ws)))))))

;;;; ---------------------------------------------------------------------------
;;;; Line handling
;;;; ---------------------------------------------------------------------------

;; Peel leading whitespace off a character list, returning
;; (reversed-whitespace . rest).
(define (span-whitespace cs)
  (let loop ([cs cs] [acc '()])
    (if (and (pair? cs) (char-whitespace? (car cs)))
      (loop (cdr cs) (cons (car cs) acc))
      (cons acc cs))))

;; Lift a body converter (char list -> string) to act on each line, leaving that
;; line's indentation and trailing padding alone. The \r of a CRLF ending is
;; whitespace, so it lands in the padding and survives; a whitespace-only line
;; is all padding and comes back untouched.
(define (per-line convert)
  (define (convert-line line)
    (let* ([lead (span-whitespace (string->list line))]
           ;; Reversed, the trailing padding is a leading one.
           [tail (span-whitespace (reverse (cdr lead)))])
      (string-append (list->string (reverse (car lead)))
        (convert (reverse (cdr tail)))
        (list->string (car tail)))))
  (lambda (s) (string-join (map convert-line (split-many s "\n")) "\n")))

;;;; ---------------------------------------------------------------------------
;;;; Recasing in place (Title Case, Sentence case)
;;;; ---------------------------------------------------------------------------

(define (contains-whitespace? cs)
  (cond
    [(null? cs) #f]
    [(char-whitespace? (car cs)) #t]
    [else (contains-whitespace? (cdr cs))]))

;; Walk `cs`, changing the case of alphanumeric characters and emitting every
;; other character verbatim.
;;
;; `capitalize` selects which word-initial letters are upper-cased:
;;   'all   -> every word                  (Title Case)
;;   'first -> only the first word's start (Sentence case)
;;
;; When `retokenise?`, each run of whitespace, _ or - collapses to a single
;; space and a space is inserted at every boundary?, so an identifier grows the
;; spaces it never had. Punctuation is still emitted where it was found.
(define (recase cs capitalize retokenise?)
  (let loop ([cs cs] [prev #f] [seen-word #f] [pending #f] [out '()])
    (cond
      [(null? cs) (list->string (reverse out))]
      [else
        (let ([current (car cs)])
          (cond
            [(apostrophe? current)
              (loop (cdr cs) prev seen-word pending (cons current out))]
            ;; A separator run becomes one space, but never a leading one.
            [(and retokenise? (word-separator? current))
              (loop (cdr cs) #f seen-word (pair? out) out)]
            [(separator? current)
              (loop (cdr cs) #f seen-word #f
                (cons current (if pending (cons #\space out) out)))]
            [else
              (let* ([next (and (pair? (cdr cs)) (cadr cs))]
                     [split (boundary? prev current next)]
                     [word-start (or (not prev) split)]
                     [cap (and word-start
                           (or (eq? capitalize 'all) (not seen-word)))]
                     [out (if (and retokenise? (or pending split))
                           (cons #\space out)
                           out)])
                (loop (cdr cs) current #t #f
                  (cons (if cap (char-upcase current) (char-downcase current))
                    out)))]))])))

;;;; ---------------------------------------------------------------------------
;;;; The conversions
;;;; ---------------------------------------------------------------------------

(define (to-uppercase s) (string-upcase s))
(define (to-lowercase s) (string-downcase s))

;; Flip the case of every cased character, leaving the rest untouched.
(define (to-alternate-case s)
  (list->string
    (map (lambda (c)
          (cond
            [(char-lower? c) (char-upcase c)]
            [(char-upper? c) (char-downcase c)]
            [else c]))
      (string->list s))))

;; Re-tokenising styles: the words are pulled out and rejoined, so punctuation
;; between them is dropped.
(define (retokenised join)
  (per-line (lambda (cs) (join (words cs)))))

;; Title and Sentence case only re-tokenise a line that has no whitespace of its
;; own to work with, so an identifier gains spaces while prose keeps its shape.
(define (recased capitalize)
  (per-line
    (lambda (cs) (recase cs capitalize (not (contains-whitespace? cs))))))

(define to-snake-case (retokenised (delimited "_" string-downcase)))
(define to-kebab-case (retokenised (delimited "-" string-downcase)))
(define to-constant-case (retokenised (delimited "_" string-upcase)))
(define to-pascal-case (retokenised (butted capitalize)))
(define to-camel-case (retokenised (butted string-downcase)))
(define to-title-case (recased 'all))
(define to-sentence-case (recased 'first))
