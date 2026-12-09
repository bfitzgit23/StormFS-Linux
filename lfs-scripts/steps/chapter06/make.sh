#!/bin/sh
# Generated from the LFS book: chapter06/make.xml
set -e

./configure --prefix=/usr   \
            --without-guile \
            --host=$LFS_TGT \
            --build=$(build-aux/config.guess)
make
make DESTDIR=$LFS install
