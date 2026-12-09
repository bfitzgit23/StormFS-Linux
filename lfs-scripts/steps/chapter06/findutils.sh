#!/bin/sh
# Generated from the LFS book: chapter06/findutils.xml
set -e

./configure --prefix=/usr                   \
            --localstatedir=/var/lib/locate \
            --host=$LFS_TGT                 \
            --build=$(build-aux/config.guess)
make
make DESTDIR=$LFS install
