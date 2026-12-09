#!/bin/sh
# Generated from the LFS book: chapter07/libksba.xml
set -e

./configure --prefix=/usr
make
make install
