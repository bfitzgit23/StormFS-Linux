#!/bin/sh
# Generated from the LFS book: chapter06/gzip.xml
set -e

./configure --prefix=/usr --host=$LFS_TGT
make
make DESTDIR=$LFS install
