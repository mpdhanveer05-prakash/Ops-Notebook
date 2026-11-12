# brewbase-ops - Brewbase operations toolkit
# make lint | fmt | test | install | uninstall      (PREFIX defaults to ~/.local)
PREFIX ?= $(HOME)/.local
LIBDIR  = $(PREFIX)/lib/brewbase-ops
BATS    = tests/test_helper/bats-core/bin/bats
SCRIPTS = $(wildcard bin/*) $(wildcard lib/*.sh)

.PHONY: lint fmt test test-deps install uninstall

# Pinned test libraries, fetched on first use (tests/test_helper/ is not committed).
BATS_CORE_TAG = v1.11.1
BATS_SUPPORT_TAG = v0.3.0
BATS_ASSERT_TAG = v2.1.0

lint:
	shellcheck -x $(SCRIPTS)
	shfmt -i 2 -ci -d $(SCRIPTS)

fmt:
	shfmt -i 2 -ci -w $(SCRIPTS)

test: test-deps
	$(BATS) tests/

test-deps:
	@test -x $(BATS) || git -c advice.detachedHead=false clone -q --depth 1 --branch $(BATS_CORE_TAG) https://github.com/bats-core/bats-core.git tests/test_helper/bats-core
	@test -d tests/test_helper/bats-support || git -c advice.detachedHead=false clone -q --depth 1 --branch $(BATS_SUPPORT_TAG) https://github.com/bats-core/bats-support.git tests/test_helper/bats-support
	@test -d tests/test_helper/bats-assert || git -c advice.detachedHead=false clone -q --depth 1 --branch $(BATS_ASSERT_TAG) https://github.com/bats-core/bats-assert.git tests/test_helper/bats-assert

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
