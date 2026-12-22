;;; org-autolist-tests.el --- Tests for org-autolist  -*- lexical-binding: t; -*-

;;; Commentary:

;; Run with `make test'.

;;; Code:

(require 'ert)
(require 'org-autolist)

(defun org-autolist-tests--type (keys text)
  "Return the result of typing KEYS in TEXT, where | marks the cursor."
  (let ((buffer (generate-new-buffer "org-autolist-test")))
    (unwind-protect
        (save-window-excursion
          (switch-to-buffer buffer)
          (org-mode)
          (org-autolist-mode)
          (insert text)
          (goto-char (point-min))
          (search-forward "|")
          (delete-char -1)
          (execute-kbd-macro (kbd keys))
          (insert "|")
          (buffer-substring-no-properties (point-min) (point-max)))
      (kill-buffer buffer))))

(defmacro org-autolist-tests--deftest (name &rest cases)
  "Define test NAME, where each of CASES is a list (KEYS BEFORE AFTER)."
  (declare (indent 1))
  `(ert-deftest ,name ()
     (pcase-dolist (`(,keys ,before ,after) ',cases)
       (ert-info ((format "%s in %S" keys before))
         (should (equal (org-autolist-tests--type keys before) after))))))

(org-autolist-tests--deftest org-autolist-return-continues-item
  ("RET" "- one|" "- one\n- |")
  ("RET" "1. one|" "1. one\n2. |")
  ("RET" "- one| two" "- one\n- |two")
  ("RET" "- [X] one|" "- [X] one\n- [ ] |")
  ("RET" "- one\n  more|" "- one\n  more\n- |")
  ("RET" "- [ ] one\n  more|" "- [ ] one\n  more\n- [ ] |")
  ("RET" "- one ::|" "- one ::\n- | :: "))

(org-autolist-tests--deftest org-autolist-return-exits-empty-item
  ("RET" "- one\n  - two\n  - |" "- one\n  - two\n- |")
  ("RET" "- one\n- |" "- one\n|")
  ("RET" "- [ ] one\n- [ ] |" "- [ ] one\n|")
  ("RET" "- one :: 1\n- | :: " "- one :: 1\n|")
  ("RET" "  - one\n  - |" "  - one\n  |")
  ("RET" "- one\n-| " "- one\n|")
  ("RET" "- [ ] one\n- [| ] " "- [ ] one\n|"))

(org-autolist-tests--deftest org-autolist-return-on-bullet-adds-item-above
  ("RET" "- one\n|- two" "- one\n- |\n- two")
  ("RET" "- one\n|- " "- one\n- |\n- ")
  ("RET" "|- one" "- |\n- one")
  ("RET" "1. one\n|2. two" "1. one\n2. |\n3. two")
  ("RET" "- one\n|  - [ ] two" "- one\n  - [ ] |\n  - [ ] two")
  ("RET" "- one\n  |- [ ] two" "- one\n  - [ ] |\n  - [ ] two")
  ;; Another Return turns the new item into a blank line.
  ("RET RET" "- one\n|- two" "- one\n|\n- two"))

(org-autolist-tests--deftest org-autolist-return-outdents-children-too
  ("RET" "- one\n  - |\n    - two" "- one\n- |\n  - two"))

(org-autolist-tests--deftest org-autolist-separate-lists-stay-separate
  ("RET" "1. one|\n\n- [ ] two" "1. one\n2. |\n\n- [ ] two")
  ("RET" "1. one\n\n- [ ] two|" "1. one\n\n- [ ] two\n- [ ] |")
  ("RET" "1. one\n\n|- two" "1. one\n\n- |\n- two")
  ("RET" "- one|\n\n+ two" "- one\n- |\n\n+ two")
  ;; Next to a parent item, or inside one.
  ("RET" "1. one\n   - two|\n\n- three" "1. one\n   - two\n   - |\n\n- three")
  ("RET" "1. one\n   - |\n\n- three" "1. one\n2. |\n\n- three")
  ("RET" "- one\n  1. two\n\n  - three|\n- four"
   "- one\n  1. two\n\n  - three\n  - |\n- four")
  ("RET" "- one\n  1. two\n\n  - |" "- one\n  1. two\n\n- |")
  ("RET" "- one\n  1. two\n\n  - three\n  - |"
   "- one\n  1. two\n\n  - three\n- |")
  ("RET" "- one\n  - two\n\n  1. |\n- three" "- one\n  - two\n\n- |\n- three")
  ("RET" "- one\n  1. two\n\n  - three\n- four|"
   "- one\n  1. two\n\n  - three\n- four\n- |")
  ("RET" "* [1/2]\n- [X] one\n  1. [X] two\n\n  - [ ] |"
   "* [1/2]\n- [X] one\n  1. [X] two\n\n- [ ] |")
  ("DEL" "1. one\n2. |two\n\n- three\n\n1. four"
   "1. one|two\n\n- three\n\n1. four")
  ("RET" "* [1/1]\n1. one\n\n- [X] two|" "* [1/2]\n1. one\n\n- [X] two\n- [ ] |")
  ("RET" "* [1/2]\n1. one\n\n- [X] two\n  - [ ] |"
   "* [1/2]\n1. one\n\n- [X] two\n- [ ] |")
  ;; With the same type of bullet, it's one list with blank lines.
  ("RET" "1. one|\n\n2. two" "1. one\n\n2. |\n\n3. two")
  ("RET" "- one|\n\n- [ ] two" "- one\n\n- |\n\n- [ ] two"))

(ert-deftest org-autolist-return-always-splits-item ()
  (let ((org-M-RET-may-split-line nil))
    (should (equal (org-autolist-tests--type "RET" "- one| two")
                   "- one\n- |two"))))

(org-autolist-tests--deftest org-autolist-return-after-leaving-list
  ("RET RET x" "- one\n- |" "- one\n\nx|")
  ("RET RET RET x" "- one\n- |" "- one\n\n\nx|")
  ("RET RET x" "- [ ] one\n- [ ] |" "- [ ] one\n\nx|")
  ("RET RET x" "  - one\n  - |" "  - one\n\n  x|")
  ("RET RET RET x" "- one\n  - two\n  - |" "- one\n  - two\n\nx|")
  ;; A paragraph that's indented to belong to the item stays in it.
  ("RET x" "- one\n  |" "- one\n\n  x|"))

(org-autolist-tests--deftest org-autolist-return-in-block
  ("RET" "- one\n  #+begin_src sh\n  ls\n  #+end_src|"
   "- one\n  #+begin_src sh\n  ls\n  #+end_src\n- |")
  ("RET" "- one\n  #+begin_quote\n  two|\n  #+end_quote"
   "- one\n  #+begin_quote\n  two\n  |\n  #+end_quote")
  ("RET" "#+begin_example\n- one|\n#+end_example"
   "#+begin_example\n- one\n|\n#+end_example"))

(org-autolist-tests--deftest org-autolist-return-splits-description
  ("RET" "- term :: one |two" "- term :: one\n  |two"))

(org-autolist-tests--deftest org-autolist-return-outside-item
  ("RET" "one|" "one\n|")
  ("RET" "* one|" "* one\n|")
  ("C-n C-f C-f C-f C-f RET" "|- one\n  | a |\n  | b |"
   "- one\n  | a |\n  | |b |")
  ("C-n C-n C-e RET" "|- one\n  | a |\n  | b |"
   "- one\n  | a |\n  | b |\n|"))

(ert-deftest org-autolist-return-follows-links ()
  (org-link-set-parameters "custom" :face 'success)
  (let* ((org-return-follows-link t)
         (followed nil)
         (org-open-at-point-functions (list (lambda () (setq followed t)))))
    (dolist (text '("- [[custom:x][li|nk]] a" "- <2022-05-|29 Sun> a"
                    "- [cite:@ke|y] a"))
      (ert-info (text)
        (setq followed nil)
        (should (equal (org-autolist-tests--type "RET" text) text))
        (should followed)))
    (dolist (link '("[[custom:x][link]]" "<2022-05-29 Sun>" "[cite:@key]"))
      (ert-info (link)
        (should (equal (org-autolist-tests--type "RET" (concat "- " link "|"))
                       (concat "- " link "\n- |")))))))

(org-autolist-tests--deftest org-autolist-delete-removes-prefix
  ("DEL" "- one\n- |two" "- one|two")
  ("DEL" "- [ ] one\n- [ ] |two" "- [ ] one|two")
  ("DEL" "- [ ] one\n- [| ] two" "- [ ] one|two")
  ("DEL" "- one\n  - [ ] |" "- one|")
  ("DEL" "- one :: 1\n- | :: " "- one :: 1|")
  ("DEL" "- |one" "|one")
  ("DEL" "- one\n\n- |two" "- one\n- |two")
  ("DEL" "- one|" "- on|"))

(org-autolist-tests--deftest org-autolist-delete-keeps-line-after-other-text
  ("DEL" "one\n- |two" "one\n|two")
  ("DEL" "* one\n- |two" "* one\n|two")
  ("DEL" "* one\n  - |two" "* one\n  |two")
  ("DEL" "- one\n  #+begin_src sh\n  ls\n  #+end_src\n- |two"
   "- one\n  #+begin_src sh\n  ls\n  #+end_src\n|two")
  ("DEL" "- one\n  more\n- |two" "- one\n  more|two"))

(org-autolist-tests--deftest org-autolist-removing-item-updates-list
  ("DEL" "1. one\n2. |two\n3. three" "1. one|two\n2. three")
  ("DEL" "1. |one\n2. two" "|one\n1. two")
  ("RET" "1. one\n2. |\n3. three" "1. one\n|\n2. three")
  ("DEL" "* [1/2]\n- [X] one\n- [ ] |two" "* [1/1]\n- [X] one|two")
  ("RET RET" "* [1/1]\n- [X] one|" "* [1/1]\n- [X] one\n|")
  ("DEL" "- |one\n  + two\n- three" "|one\n  + two\n- three")
  ;; The rest of the list isn't reindented, and other bullets stay the same.
  ("DEL" "- one\n- |two\n-" "- one|two\n-")
  ("DEL" "1. one\n     - sub\n2. two\n3. |three\n4. four"
   "1. one\n     - sub\n2. two|three\n3. four"))

(ert-deftest org-autolist-delete-respects-region ()
  (let ((transient-mark-mode t))
    (should (equal (org-autolist-tests--type
                    "C-e C-SPC M-m C-f C-f DEL" "- one\n|- two")
                   "- one\n- |"))))

(ert-deftest org-autolist-delete-can-be-disabled ()
  (let ((org-autolist-enable-delete nil))
    (should (equal (org-autolist-tests--type "DEL" "- one\n- |two")
                   "- one\n-|two"))))

(ert-deftest org-autolist-delete-works-with-evil ()
  ;; Evil binds Backspace to its own command, which it may define after the mode
  ;; is first enabled.
  (org-autolist-tests--type "RET" "- one|")
  (defalias 'evil-delete-backward-char-and-join
    (lambda () (interactive) (delete-char -1)))
  (should (equal (org-autolist-tests--type
                  "M-x evil-delete-backward-char-and-join RET"
                  "- [ ] one\n- [ ] |")
                 "- [ ] one|")))

(ert-deftest org-autolist-mode-is-buffer-local ()
  (org-autolist-tests--type "RET" "- one|")
  (with-temp-buffer
    (org-mode)
    (insert "- one")
    (org-return)
    (should-not (string-match-p "\n- " (buffer-string)))))

(provide 'org-autolist-tests)
;;; org-autolist-tests.el ends here
