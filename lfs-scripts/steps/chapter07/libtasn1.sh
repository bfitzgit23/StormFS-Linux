#!/bin/sh
# Generated from the LFS book: chapter07/libtasn1.xml
set -e

./configure --prefix=/usr --disable-static
make
make install
