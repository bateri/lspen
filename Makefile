# lspen is one native file: pencere's Lua runner with the program (src/program/), the page
# (src/view/page.lua) and the pictures (src/assets/) packed into it. The gate is here; the pencere it
# is built and tested with (the pin, PENCERE_SRC) is tools/pen.mk.
.PHONY: check fmt lint build dev test
NAME = lspen
.DEFAULT_GOAL := check
include tools/pen.mk

# The Lua files are formatted with StyLua (cargo install stylua --locked --features luau).
STYLUA ?= stylua

# A pencere that is named on the command line (PENCERE=...) is taken as it is, built by whoever named it
# (a pencere being changed alongside lspen, as the pin says it is not yet): it is not built again here.
ifeq ($(origin PENCERE),command line)
NEEDS_PENCERE =
else
NEEDS_PENCERE = pencere
endif

# fmt formats the Lua files.
fmt:
	$(STYLUA) src test

# lint is the formatting, checked.
lint:
	@command -v "$(STYLUA)" >/dev/null || { echo "lint: StyLua is not installed: cargo install stylua --locked --features luau"; exit 1; }
	$(STYLUA) --check src test

# build makes dist/lspen, the program for this machine, as one file.
build: $(NEEDS_PENCERE)
	"$(PENCERE)" build --name $(NAME) -o dist/lspen

# dev runs lspen from its files in this pane, and again when one of them changes: in a pane of a
# terminal that hosts pencere (bateri). What it prints goes to .pencere/log.
dev: $(NEEDS_PENCERE)
	"$(PENCERE)" dev --name $(NAME)

# test runs the tests of the program and of the page (the page is opened under a host with no screen).
test: $(NEEDS_PENCERE)
	"$(PENCERE)" test

# check is the gate: formatting, the program built and the tests.
check: lint build test
