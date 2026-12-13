#!/bin/sh
# Generated from the LFS book: chapter07/pkgconf.xml
set -e

./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/pkgconf-3.0.11
make
make install
# -f: chapter 6, or an earlier run of this step, already made these links.
ln -sfv pkgconf   /usr/bin/pkg-config
ln -sfv pkgconf.1 /usr/share/man/man1/pkg-config.1
