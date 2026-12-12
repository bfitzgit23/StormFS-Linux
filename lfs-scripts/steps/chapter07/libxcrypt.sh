#!/bin/sh
# Generated from the LFS book: chapter08/libxcrypt.xml
set -e

./configure --prefix=/usr                  \
            --enable-hashes=strong,glibc   \
            --enable-obsolete-api=no       \
            --disable-static               \
            --disable-failure-tokens
make
make install
