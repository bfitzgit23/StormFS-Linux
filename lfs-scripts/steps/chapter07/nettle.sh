#!/bin/sh
# Generated from the LFS book: chapter07/nettle.xml
set -e

./configure --prefix=/usr --disable-static &&
make
make install
chmod   -v   755 /usr/lib/lib{hogweed,nettle}.so
