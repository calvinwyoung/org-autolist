;;; org-autolist.el --- Improved list management in org-mode  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Calvin Young

;; Author: Calvin Young
;; Keywords: lists, checklists, org-mode
;; Homepage: https://github.com/calvinwyoung/org-autolist
;; Version: 0.16
;; Package-Requires: ((emacs "26.1") (org "9.1"))

;; This file is not part of GNU Emacs.

;;; License:

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 3, or (at your option)
;; any later version.
;;
;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.
;;
;; You should have received a copy of the GNU General Public License
;; along with GNU Emacs.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; `org-autolist` makes org-mode lists behave more like lists in non-programming
;; editors such as Google Docs, MS Word, and OS X Notes.
;;
;; When editing a list item, pressing "Return" will insert a new list item
;; automatically. This works for both bullet points and checkboxes, so there's
;; no need to think about whether to use `M-<return>` or `M-S-<return>`. Similarly,
;; pressing "Backspace" at the beginning of a list item deletes the bullet /
;; checkbox, and moves the cursor to the end of the previous line.
;;
;; To enable org-autolist mode in the current buffer:
;;
;;   (org-autolist-mode)
;;
;; To enable it whenever you open an org file, add this to your init.el:
;;
;;   (add-hook 'org-mode-hook (lambda () (org-autolist-mode)))
;;
;; To disable backspace deleting the whole list item, add this:
;;
;;   (setq org-autolist-enable-delete nil)
;;

;;; Code:



(require 'cl-lib)
(require 'org)
(require 'org-element)

(defgroup org-autolist ()
  "Options for `org-autolist'."
  :group 'org
  :prefix "org-autolist-"
  :tag "Org Autolist")



;;; Customization variables

(defcustom org-autolist-enable-delete t
  "Controls auto-deletion of list prefixes when typing e.g. \
`\\<org-mode-map>\\[delete-backward-char]'.

By default, hitting backspace after a list item prefix will not
just delete the character, but the whole prefix. In case of
checkboxes like “- [ ] this”, backward deletion before “this”
will remove the checkbox and the dash.

Set to nil to disable automatic removal."
  :type 'boolean
  :group 'org-autolist)



;;; Minor mode

;;;###autoload
(define-minor-mode org-autolist-mode
  "Enables improved list management in `org-mode'."
  :lighter " Autolist"
  ;; Advise the commands instead of binding keys, so that this also works for
  ;; configurations that call them from their own commands, like Doom Emacs. The
  ;; advice does nothing in buffers where the mode is off, so it can stay.
  (when org-autolist-mode
    (advice-add 'org-return :around #'org-autolist--return)
    (advice-add 'org-delete-backward-char :around
                #'org-autolist--delete-backward-char)
    (advice-add 'evil-delete-backward-char-and-join :around
                #'org-autolist--delete-backward-char)))



;;; Internal functions

(defun org-autolist--item-at-point ()
  "Return the list item that Return should continue, or nil.
This is the item whose text point is in.  Other elements inside an item,
such as source blocks, only count when point is at their very end."
  ;; Look from the end of the line because, before the first bullet of a list,
  ;; Org reports the list itself rather than its first item.
  (let* ((element (save-excursion (end-of-line) (org-element-at-point)))
         (type (org-element-type element))
         (item (if (eq type 'item)
                   element
                 (org-element-property :parent element)))
         ;; Elements include any blank lines that follow them.
         (text-end (save-excursion
                     (goto-char (org-element-property :end element))
                     (skip-chars-backward " \t\n")
                     (line-end-position))))
    (and (eq (org-element-type item) 'item)
         (if (memq type '(item paragraph))
             (<= (point) text-end)
           (= (point) text-end))
         item)))

(defun org-autolist--item-prefix-end ()
  "Return the position where the text of the item on this line starts.
Everything before it is the item's prefix: the bullet, the counter, the
checkbox, and the \"::\" of a description item that is still blank.
Return nil if no item starts on this line."
  (save-excursion
    (when (org-at-item-p)
      (beginning-of-line)
      (looking-at org-list-full-item-re)
      (goto-char (or (match-beginning 4) (match-end 0)))
      (if (looking-at "::[ \t]*$")
          (match-end 0)
        (point)))))

(defun org-autolist--follow-link-p ()
  "Return non-nil if Return should follow the link at point."
  (when org-return-follows-link
    (let ((link (org-element-lineage (org-element-context)
                                     '(link timestamp citation) t)))
      (and link
           (< (point) (- (org-element-property :end link)
                         (org-element-property :post-blank link)))))))

(defun org-autolist--after-item-text-p ()
  "Return non-nil if the previous line is the text of a list item."
  (save-excursion
    (when (zerop (forward-line -1))
      (end-of-line)
      (let ((element (org-element-at-point)))
        (when (eq (org-element-type element) 'paragraph)
          (setq element (org-element-property :parent element)))
        (eq (org-element-type element) 'item)))))

(defun org-autolist--bullet-type (item struct)
  "Return the bullet of ITEM in STRUCT, with any number replaced by 1."
  (replace-regexp-in-string "[[:alnum:]]+" "1"
                            (org-trim (org-list-get-bullet item struct))))

(defun org-autolist--separate-lists (prevs struct)
  "Return PREVS, the previous items in STRUCT, without links between lists.
Org treats lists as one if there's only one blank line between them.  Here,
they're separate if they also have different types of bullets."
  (let (types)
    (mapcar
     (pcase-lambda (`(,item . ,prev))
       ;; Compare with the first item of the list, since Org gives the others
       ;; the same type of bullet.
       (let ((type (org-autolist--bullet-type item struct))
             (list-type (cdr (assq prev types))))
         (when (and prev
                    (not (equal type list-type))
                    (save-excursion
                      (goto-char item)
                      (org-previous-line-empty-p)))
           (setq prev nil))
         (push (cons item (if prev list-type type)) types)
         (cons item prev)))
     prevs)))

(defun org-autolist--call-with-separate-lists (function &rest args)
  "Call FUNCTION with ARGS while Org uses `org-autolist--separate-lists'."
  (let ((prevs-alist (symbol-function 'org-list-prevs-alist)))
    (cl-letf (((symbol-function 'org-list-prevs-alist)
               (lambda (struct)
                 (org-autolist--separate-lists (funcall prevs-alist struct)
                                               struct))))
      (apply function args))))

(defun org-autolist--update-list ()
  "Update the numbers and checkbox counts of a list that lost an item at point.
Unlike `org-list-repair', leave the indentation and other bullets alone."
  (save-excursion
    ;; If the first item was removed, the list starts on the next line.
    (goto-char (or (org-in-item-p) (line-beginning-position 2)))
    (when (org-at-item-p)
      (let* ((struct (org-list-struct))
             (old-struct (copy-tree struct)))
        (org-list-struct-fix-bul struct
                                 (org-autolist--separate-lists
                                  (org-list-prevs-alist struct) struct))
        (dolist (item (mapcar #'car struct))
          (let ((type (org-autolist--bullet-type item old-struct)))
            (unless (and (string-prefix-p "1" type)
                         (equal type (org-autolist--bullet-type item struct)))
              (org-list-set-bullet item struct
                                   (org-list-get-bullet item old-struct)))))
        (org-list-struct-apply-struct struct old-struct))))
  (org-update-checkbox-count-maybe))

(defun org-autolist--insert-item (checkbox)
  "Insert a new item at point, with a checkbox if CHECKBOX is non-nil."
  (let* ((item (org-in-item-p))
         (struct (save-excursion
                   (goto-char item)
                   (org-list-struct)))
         (all-prevs (org-list-prevs-alist struct))
         (prevs (org-autolist--separate-lists all-prevs struct))
         (first (org-list-get-list-begin item struct prevs))
         ;; The user option is about `org-meta-return', not Return.
         (org-M-RET-may-split-line t))
    (save-restriction
      ;; Org adds a blank line before the new item if there's one anywhere
      ;; above it, so hide the one that separates this list from another.
      (when (org-list-get-prev-item first struct all-prevs)
        (narrow-to-region first (org-list-get-list-end item struct prevs)))
      (org-autolist--call-with-separate-lists #'org-insert-item checkbox)))
  ;; Org has to see all of the lists to count their checkboxes.
  (org-update-checkbox-count-maybe))

(defun org-autolist--exit-item (item)
  "Outdent the empty ITEM at point, or remove it if it's at the top level."
  (let ((container (org-element-property
                    :parent (org-element-property :parent item))))
    (if (eq (org-element-type container) 'item)
        (progn
          ;; Use the bullet of the outer list, so that the item joins it.
          (save-excursion
            (back-to-indentation)
            (delete-char (length (org-element-property :bullet item)))
            (insert-before-markers (org-element-property :bullet container)))
          (org-autolist--call-with-separate-lists #'org-outdent-item-tree)
          (org-update-checkbox-count-maybe))
      (delete-region (save-excursion (back-to-indentation) (point))
                     (line-end-position))
      (org-autolist--update-list))))

(defun org-autolist--return (org-return &rest args)
  "Continue the list item at point, or call ORG-RETURN with ARGS.

- In a list item, insert a new item, with a checkbox if this one has one.
  On the bullet or before it, the new item goes above.
- After the bullet of an empty item, outdent the item, or end the list if
  it's at the top level.
- On a blank line after an item, add another one with the same indentation."
  (let* ((item (and org-autolist-mode
                    (not (org-autolist--follow-link-p))
                    (org-autolist--item-at-point)))
         (prefix-end (and item (org-autolist--item-prefix-end))))
    (cond
     ;; Org counts one blank line after an item as part of it, so it would indent
     ;; the next line even right after leaving the list.
     ((and org-autolist-mode
           (save-excursion (beginning-of-line) (looking-at-p "[ \t]*$"))
           (org-in-item-p))
      (save-excursion
        (beginning-of-line)
        (insert-before-markers "\n")))
     ((null item)
      (apply org-return args))
     ((and (eql prefix-end (line-end-position))
           (> (current-column) (current-indentation)))
      (org-autolist--exit-item item))
     ;; Splitting a description would move the rest of it to an item with no
     ;; term, so just break the line.
     ((and (org-element-property :tag item)
           (not (eolp))
           (> (point) (or prefix-end 0)))
      (apply org-return args))
     (t
      (org-autolist--insert-item (org-element-property :checkbox item))))))

(defun org-autolist--delete-backward-char (delete-backward-char &rest args)
  "Delete the item prefix before point, or call DELETE-BACKWARD-CHAR with ARGS.

- In an item's prefix, delete it and join the text to the item above.
- If there's no item text right above, only delete the prefix.
- If the previous line is blank, delete that line instead."
  (let ((prefix-end (and org-autolist-mode
                         org-autolist-enable-delete
                         (not (use-region-p))
                         (org-autolist--item-prefix-end))))
    (cond
     ((or (null prefix-end) (> (point) prefix-end))
      (apply delete-backward-char args))
     ((org-previous-line-empty-p)
      (delete-region (line-beginning-position 0) (line-beginning-position)))
     (t
      (delete-region (if (org-autolist--after-item-text-p)
                         (line-end-position 0)
                       (save-excursion (back-to-indentation) (point)))
                     prefix-end)
      (org-autolist--update-list)))))

(provide 'org-autolist)
;;; org-autolist.el ends here
