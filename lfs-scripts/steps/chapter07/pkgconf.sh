#!/bin/sh
# Generated from the LFS book: chapter07/pkgconf.xml
set -e

./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/pkgconf-3.0.11
make
make install
ln -sv pkgconf   /usr/bin/pkg-config
ln -sv pkgconf.1 /usr/share/man/man1/pkg-config.1
