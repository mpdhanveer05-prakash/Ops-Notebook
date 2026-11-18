# Brewbase orders-api: the pipeline, by hand. Run `make ci` from the repository root.
SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
API := orders-api
VERSION ?= 0.1.0
GIT_SHA ?= $(shell git rev-parse --short HEAD 2>/dev/null || echo unknown)

.PHONY: ci deps lint test build package timings clean

# The order of the prerequisites is the order of the stages: cheap and likely-to-fail first.
ci: deps lint test build package

# deps is a stamp: npm ci reruns only when package-lock.json changes
deps: $(API)/node_modules/.package-lock.json

$(API)/node_modules/.package-lock.json: $(API)/package-lock.json
	@cd $(API) && npm ci --no-audit --no-fund

lint: deps
	@cd $(API) && npm run --silent lint && npm run --silent format:check

test: deps
	@cd $(API) && npm run --silent test:coverage

build: deps
	@cd $(API) && APP_VERSION=$(VERSION) GIT_SHA=$(GIT_SHA) npm run --silent build

package: build
	@cd $(API) && npm run --silent package
	@ls -l $(API)/dist/*.tgz

timings:
	@bash scripts/timings.sh

clean:
	@rm -rf $(API)/dist $(API)/coverage $(API)/reports
