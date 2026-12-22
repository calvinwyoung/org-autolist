# Use another Emacs with: make test EMACS=/path/to/emacs
EMACS ?= emacs

.PHONY: test
test:
	$(EMACS) -Q --batch -L . -l org-autolist-tests.el -f ert-run-tests-batch-and-exit
