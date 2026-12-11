#!/bin/sh
# Generated from the LFS book: chapter05/linux-headers.xml
set -e

make mrproper
make headers
find usr/include -type f ! -name '*.h' -delete
# The book copies the result into the target: glibc configures with
# --with-headers=$LFS/usr/include, so without this line it finds no headers.
cp -rv usr/include/. "$LFS/usr/include/"
