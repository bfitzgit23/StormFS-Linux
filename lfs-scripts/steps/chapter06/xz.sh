#!/bin/sh
# Generated from the LFS book: chapter06/xz.xml
set -e

./configure --prefix=/usr                     \
            --host=$LFS_TGT                   \
            --build=$(build-aux/config.guess) \
            --disable-static                  \
            --docdir=/usr/share/doc/xz-5.8.4
make
make DESTDIR=$LFS install
rm -v $LFS/usr/lib/liblzma.la
