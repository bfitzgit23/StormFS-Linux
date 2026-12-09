#!/bin/sh
# Generated from the LFS book: chapter07/libgcrypt.xml
set -e

./configure --prefix=/usr
make
make -C doc html
makeinfo --html --no-split -o doc/gcrypt_nochunks.html doc/gcrypt.texi
makeinfo --plaintext       -o doc/gcrypt.txt           doc/gcrypt.texi
make install
