#!/bin/sh
# Generated from the LFS book: chapter07/libassuan.xml
set -e

./configure --prefix=/usr
make
make -C doc html
makeinfo --html --no-split -o doc/assuan_nochunks.html doc/assuan.texi
makeinfo --plaintext       -o doc/assuan.txt           doc/assuan.texi
make install
