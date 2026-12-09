#!/bin/sh
# Generated from the LFS book: chapter07/fakeroot.xml
set -e

./configure --prefix=/usr     \
            --libdir=/usr/lib \
            --disable-static  \
            --with-ipc=sysv
sed '/SUBDIRS/s/doc //' -i Makefile
make
make install
