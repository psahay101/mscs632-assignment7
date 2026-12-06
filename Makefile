# Builds the C and OCaml versions (the Python version needs no build).
CC ?= gcc
CFLAGS = -std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Werror -O2 -ffp-contract=off
OCAMLFLAGS = -w +a-4-9-40-41-42-44-45-70 -warn-error +a

all: c/stats ocaml/stats

c/stats: c/stats.c
	$(CC) $(CFLAGS) -o $@ $< -lm

# AddressSanitizer + LeakSanitizer + UBSan build, used by tests/check.sh
c/stats-asan: c/stats.c
	$(CC) $(CFLAGS) -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer -o $@ $< -lm

ocaml/stats: ocaml/stats.ml
	cd ocaml && ocamlopt $(OCAMLFLAGS) -o stats stats.ml && rm -f stats.cmi stats.cmx stats.o

test: all
	tests/check.sh

clean:
	rm -f c/stats c/stats-asan ocaml/stats ocaml/*.cm* ocaml/*.o

.PHONY: all test clean
