#!/bin/sh
# Generated from the LFS book: chapter07/zlib.xml
set -e

./configure --prefix=/usr
make
make install
rm -fv /usr/lib/libz.a
