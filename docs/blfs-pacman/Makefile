# Makefile for the StormFS BLFS (with pacman) book
#
#   make            build the no-chunks HTML book (default)
#   make chunks     build one HTML page per chapter
#   make wget-list  collect the source URLs of every package in the tree
#   make check      verify the wget-list URL syntax
#   make clean      remove generated output
#
# Requires python3 with the "markdown" package.

BOOK_TITLE    := StormFS Beyond Linux From Scratch (with Pacman)
BOOK_SUBTITLE := BLFS 13.1-style packages with pacman and SysVinit

PYTHON      ?= $(shell command -v python3 2>/dev/null || which python3 2>/dev/null || echo python3)
TOOLS_DIR   := $(abspath ../book-tools)
BUILDER     := $(TOOLS_DIR)/build.py
CHAPTERS    := $(sort $(wildcard chapters/*.md))
HTML_DIR    := html
STAMP       := $(HTML_DIR)/.built
CHUNKS_STAMP := $(HTML_DIR)/.chunks-built

.PHONY: all html nochunks chunks wget-list check clean help

all: nochunks
html: nochunks

nochunks: $(STAMP)

$(STAMP): README.md $(CHAPTERS) $(BUILDER)
	$(PYTHON) $(BUILDER) --mode nochunks --title "$(BOOK_TITLE)" --subtitle "$(BOOK_SUBTITLE)" \
		--out $(HTML_DIR) --stamp $@ README.md chapters

chunks: README.md $(CHAPTERS) $(BUILDER)
	$(PYTHON) $(BUILDER) --mode chunks --title "$(BOOK_TITLE)" --subtitle "$(BOOK_SUBTITLE)" \
		--out $(HTML_DIR) --stamp $(CHUNKS_STAMP) README.md chapters

wget-list:
	$(PYTHON) gen-wget-list.py --output wget-list

check: wget-list
	@echo "verifying wget-list URL syntax..."
	@$(PYTHON) -c "import sys; urls=[l.strip() for l in open('wget-list', encoding='utf-8') if l.strip()]; bad=[u for u in urls if not u.startswith(('http://','https://','ftp://'))]; sys.exit('bad URLs: %s' % bad if bad else print('%d URLs OK' % len(urls)))"

clean:
	rm -rf $(HTML_DIR)

help:
	@echo "Targets: all | html | nochunks | chunks | wget-list | check | clean"
