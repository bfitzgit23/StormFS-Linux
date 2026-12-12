#!/bin/sh
# Generated from the LFS book: chapter08/libxcrypt.xml
set -e

# GCC 16 gives new warnings, and libxcrypt turns warnings into errors.
# Keep the warnings, but let the build continue.
CFLAGS="-g -O2 -Wno-error" ./configure --prefix=/usr \
            --enable-hashes=strong,glibc   \
            --enable-obsolete-api=no       \
            --disable-static               \
            --disable-failure-tokens
make
make install
