# brewbase-ops - Brewbase operations toolkit
# make lint | fmt | test | install | uninstall      (PREFIX defaults to ~/.local)
PREFIX ?= $(HOME)/.local
LIBDIR  = $(PREFIX)/lib/brewbase-ops
BATS    = tests/test_helper/bats-core/bin/bats
SCRIPTS = $(wildcard bin/*) $(wildcard lib/*.sh)

.PHONY: lint fmt test install uninstall

lint:
	shellcheck -x $(SCRIPTS)
	shfmt -i 2 -ci -d $(SCRIPTS)

fmt:
	shfmt -i 2 -ci -w $(SCRIPTS)

test:
	$(BATS) tests/

install:
	install -d $(LIBDIR)/bin $(LIBDIR)/lib $(LIBDIR)/etc $(PREFIX)/bin
	install -m 755 bin/* $(LIBDIR)/bin/
	install -m 644 lib/*.sh $(LIBDIR)/lib/
	install -m 644 etc/ops.conf $(LIBDIR)/etc/
	for f in bin/*; do ln -sfn $(LIBDIR)/$$f $(PREFIX)/bin/$${f#bin/}; done
	@echo "installed to $(LIBDIR); commands linked in $(PREFIX)/bin"

uninstall:
	for f in bin/*; do rm -f $(PREFIX)/bin/$${f#bin/}; done
	rm -f $(LIBDIR)/bin/* $(LIBDIR)/lib/* $(LIBDIR)/etc/*
	rmdir $(LIBDIR)/bin $(LIBDIR)/lib $(LIBDIR)/etc $(LIBDIR)
