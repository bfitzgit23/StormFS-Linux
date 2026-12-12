#!/bin/sh
# Generated from the LFS book: chapter08/libxcrypt.xml
set -e

sed -i '/strtox/d' lib/crypt-portability.c
./configure --prefix=/usr                  \
            --enable-hashes=strong,glibc   \
            --enable-obsolete-api=no       \
            --disable-static               \
            --disable-failure-tokens
make
make install
