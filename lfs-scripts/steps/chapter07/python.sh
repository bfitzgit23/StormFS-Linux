#!/bin/sh
# Generated from the LFS book: chapter07/python.xml
set -e

./configure --prefix=/usr   \
            --enable-shared \
            --without-ensurepip
make
make install
