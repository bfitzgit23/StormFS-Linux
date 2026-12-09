#!/bin/sh
# Generated from the LFS book: chapter07/bison.xml
set -e

./configure --prefix=/usr \
            --docdir=/usr/share/doc/bison-3.8.2
make
make install
