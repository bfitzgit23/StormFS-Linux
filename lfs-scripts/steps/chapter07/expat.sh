#!/bin/sh
# Generated from the LFS book: chapter07/expat.xml
set -e

./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/expat-2.11.0
make
make install
