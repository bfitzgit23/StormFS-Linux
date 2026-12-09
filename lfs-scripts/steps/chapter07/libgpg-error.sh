#!/bin/sh
# Generated from the LFS book: chapter07/libgpg-error.xml
set -e

./configure --prefix=/usr
make
make install
