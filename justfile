# clonsol recipes. `just run` needs only Nix; the others run inside
# `nix develop`, which provides SBCL with every dependency.

set positional-arguments

default:
    @just --list

# Open clonsol (Slynk on localhost:4005), e.g. just run --selftest
run *args:
    nix run . -- "$@"

# Start the development image from source with Slynk (CLONSOL_SLYNK_PORT, default 4005)
dev:
    nix develop -c sbcl --load dev.lisp

# Run the FiveAM unit tests
test:
    nix develop -c sbcl --noinform --non-interactive --no-userinit --load test.lisp

# Run clint on src/
lint:
    nix develop -c clint --fail-on error src

# Build ./result/bin/clonsol
build:
    nix build

# Run every Nix check (build, tests, executable, lint)
check:
    nix flake check -L

# Recipes for the author's own machines, when present.
import? 'tailnet.just'
