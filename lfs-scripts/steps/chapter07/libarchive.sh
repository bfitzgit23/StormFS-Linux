#!/bin/sh
# Generated from the LFS book: chapter07/libarchive.xml
set -e

./configure --prefix=/usr --disable-static
make
make install
ln -sfv bsdunzip /usr/bin/unzip
