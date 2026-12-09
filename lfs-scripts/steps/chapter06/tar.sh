#!/bin/sh
# Generated from the LFS book: chapter06/tar.xml
set -e

./configure --prefix=/usr                     \
            --host=$LFS_TGT                   \
            --build=$(build-aux/config.guess)
make
make DESTDIR=$LFS install
