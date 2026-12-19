;; Tests which don't fit anywhere else

(ert-deftest sp-test-sp-point-in-symbol-at-the-eob ()
  "When the point is `eobp' it should not be in symbol."
  (sp-test-with-temp-elisp-buffer "foo-bar|"
    (should (not (sp-point-in-symbol)))))

(ert-deftest sp-test-sp-point-in-comment-inside-string ()
  (sp-test-with-temp-elisp-buffer "\"foo |;foo-bar\""
    (should-not (sp-point-in-comment))))

(ert-deftest sp-test-sp-point-in-symbol-inside-symbol ()
  "When the point is inside symbol it should be in symbol."
  (sp-test-with-temp-elisp-buffer "foo-|bar"
    (should (sp-point-in-symbol)))
  (sp-test-with-temp-elisp-buffer "foo-b|ar"
    (should (sp-point-in-symbol))))

;; #634
(ert-deftest sp-test-sp-skip-backward-to-symbol-sexp-at-the-end-of-comment ()
  "When we are skipping backward and land on a sexp delimiter
right at the end of comment, and we started outside a comment, we
should skip the current comment instead of ending on the
delimiter."
  (sp-test-with-temp-elisp-buffer "foo\n;; (bar)\n|baz"
    (sp-skip-backward-to-symbol)
    (insert "|")
    (should (equal (buffer-string) "foo|\n;; (bar)\nbaz")))

  (sp-test-with-temp-elisp-buffer "foo\n;; \"bar\"\n|baz"
    (sp-skip-backward-to-symbol)
    (insert "|")
    (should (equal (buffer-string) "foo|\n;; \"bar\"\nbaz"))))

(ert-deftest sp-test-sp-skip-backward-to-symbol-reset-prefix ()
  "If the first skip was a prefix skip, we need to reset the
prefix after jumping over it, otherwise each successive skip
would move (length prefix) characters"
  (let ((sp-sexp-prefix '((emacs-lisp-mode regexp "\\(?:aaa\\)"))))
    (sp-test-with-temp-elisp-buffer "foo bar aaa|(baz)"
      (sp-skip-backward-to-symbol)
      (sp-buffer-equals "foo bar| aaa(baz)"))))

(ert-deftest sp-test-looking-back ()
  (sp-test-with-temp-elisp-buffer "foo \\|\\ bar"
    (should (sp--looking-back "\\\\+"))
    (should (eq (match-end 0) 6)))

  (sp-test-with-temp-elisp-buffer "OPEN|CLOSE"
    (should (not (sp--looking-back "OPEN\\>"))))

  (sp-test-with-temp-elisp-buffer "OPEN| CLOSE"
    (should (sp--looking-back "OPEN\\>"))
    (should (eq (match-end 0) 5))))

(ert-deftest sp-test-char-is-escaped-p ()
  (sp-test-with-temp-elisp-buffer "\\|t"
    (should (sp-char-is-escaped-p)))

  (sp-test-with-temp-elisp-buffer "\\\\|t"
    (should (not (sp-char-is-escaped-p))))

  (sp-test-with-temp-elisp-buffer "\\\\\\\\\\\\\\\\\\\\\\\\\\\\\\|t"
    (should (sp-char-is-escaped-p)))

  (sp-test-with-temp-elisp-buffer "\\\\\\\\\\\\\\\\\\\\\\\\\\\\\\\\|t"
    (should (not (sp-char-is-escaped-p))))

  (sp-test-with-temp-elisp-buffer "\\\\|"
    (should (not (sp-char-is-escaped-p))))

  (sp-test-with-temp-elisp-buffer "\"foo bar \\\"| baz\""
    (should (sp-char-is-escaped-p (1- (point))))))

(ert-deftest sp-test-sp--strict-regexp-opt-no-strings ()
  "`sp--strict-regexp-opt' on nil input should return unmatchable regexp.

This is not consistent with `regexp-opt' which returns empty string."
  (should (equal "^\\<$" (sp--strict-regexp-opt nil))))

(ert-deftest sp-test-sp--get-stringlike-regexp-with-delimiter ()
  "In case there are string-like delimiters we should return a
regexp that matches them."
  (let ((sp-pairs '((t . ((:open "\"" :close "\"" :actions (insert wrap autoskip navigate)))))))
    (sp-test-with-temp-elisp-buffer "foo |\"bar\""
      (should (sp--looking-at-p (sp--get-stringlike-regexp))))
    (sp-test-with-temp-elisp-buffer "\"bar\"| baz"
      (should (sp--looking-back-p (sp--get-stringlike-regexp))))))

(ert-deftest sp-test-sp--get-stringlike-regexp-with-no-delimiter ()
  "In case there is no string-like delimiter we should return a
regexp that never matches anything."
  (let ((sp-pairs '((t . ((:open "(" :close ")" :actions (insert wrap autoskip navigate)))))))
    (sp-test-with-temp-elisp-buffer "foo |\"bar\""
      (should-not (sp--looking-at-p (sp--get-stringlike-regexp))))
    (sp-test-with-temp-elisp-buffer "\"bar\"| baz"
      (should-not (sp--looking-back-p (sp--get-stringlike-regexp))))
    (sp-test-with-temp-elisp-buffer "foo |(bar)"
      (should-not (sp--looking-at-p (sp--get-stringlike-regexp))))
    (sp-test-with-temp-elisp-buffer "(bar)| baz"
      (should-not (sp--looking-back-p (sp--get-stringlike-regexp))))))

(ert-deftest sp-test-sp--all-pairs-to-insert-skips-predicates-on-mismatch ()
  "Non-matching pairs should not invoke `:when'/`:unless' predicates."
  (let* ((pred-calls 0)
         (pred (lambda (&rest _) (cl-incf pred-calls) t))
         (sp-pairs `((t . ((:open "(" :close ")" :actions (insert wrap) :when (,pred))
                           (:open "``" :close "''" :trigger "\"" :actions (insert wrap) :when (,pred)))))))
    (sp-test-with-temp-elisp-buffer "foo|"
      (should-not (sp--all-pairs-to-insert))
      (should (= pred-calls 0)))
    (sp-test-with-temp-elisp-buffer "foo(|"
      (let ((res (sp--all-pairs-to-insert)))
        (should (eq (car res) :open))
        (should (= (length (cdr res)) 1))
        (should (= pred-calls 1))))
    (setq pred-calls 0)
    (sp-test-with-temp-elisp-buffer "foo\"|"
      (let ((res (sp--all-pairs-to-insert)))
        (should (eq (car res) :trigger))
        (should (= (length (cdr res)) 1))
        (should (= pred-calls 1))))
    ;; Rejected trigger falls back to matching opener
    (let* ((reject (lambda (&rest _) nil))
           (allow (lambda (&rest _) t))
           (sp-pairs `((t . ((:open "``" :close "''" :trigger "\"" :actions (insert) :when (,reject))
                             (:open "\"" :close "\"" :actions (insert) :when (,allow)))))))
      (sp-test-with-temp-elisp-buffer "foo\"|"
        (let ((res (sp--all-pairs-to-insert)))
          (should (eq (car res) :open))
          (should (equal (plist-get (cadr res) :open) "\"")))))))

(ert-deftest sp-test-sp--strict-regexp-opt-cache-and-syntax ()
  "`sp--strict-regexp-opt' caches results, treats ' as punctuation,
preserves group order, and reflects live syntax-table changes."
  (let ((sp--strict-regexp-opt-cache (make-hash-table :test 'equal))
        (regexp-opt-calls 0))
    (cl-letf* ((orig-ro (symbol-function 'regexp-opt))
               ((symbol-function 'regexp-opt)
                (lambda (&rest args)
                  (cl-incf regexp-opt-calls)
                  (apply orig-ro args))))
      (with-temp-buffer
        (let ((tbl (make-syntax-table)))
          ;; Give ?' word syntax to verify the punctuation override
          (modify-syntax-entry ?' "w" tbl)
          (set-syntax-table tbl)
          (let* ((inputs '("foo" "'" "\\left(" "\\lfloor"))
                 (r1 (sp--strict-regexp-opt inputs))
                 (calls-after-first regexp-opt-calls)
                 (r2 (sp--strict-regexp-opt inputs)))
            ;; Cache hit returns identical string without calling regexp-opt again
            (should (equal r1 r2))
            (should (> calls-after-first 0))
            (should (= regexp-opt-calls calls-after-first))
            ;; ?' must not get \< \> word boundaries
            (should (string-match-p r1 "a'b"))
            ;; word pair "foo" must not match inside "foobar"
            (should-not (string-match-p (concat "\\`" r1) "foobar"))
            (should (string-match-p (concat "\\`" r1) "foo "))
            ;; Live syntax-table change produces updated regexp
            (modify-syntax-entry ?\( "w" tbl)
            (let ((r3 (sp--strict-regexp-opt '("("))))
              (should (string-match-p "\\\\<" r3)))
            (modify-syntax-entry ?\( "(" tbl)
            (let ((r4 (sp--strict-regexp-opt '("("))))
              (should-not (string-match-p "\\\\<" r4)))
            ;; Strings with `syntax-table' text properties honor them when
            ;; `parse-sexp-lookup-properties' is non-nil
            (let ((parse-sexp-lookup-properties t)
                  (prop-a (propertize "a" 'syntax-table (string-to-syntax "."))))
              (should-not (string-match-p "\\\\<" (sp--strict-regexp-opt (list prop-a))))
              (should (string-match-p "\\\\<" (sp--strict-regexp-opt '("a"))))
              (should-not (string-match-p "\\\\<" (sp--strict-regexp-quote prop-a)))
              (should (string-match-p "\\\\<" (sp--strict-regexp-quote "a"))))))))))
