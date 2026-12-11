#!/bin/sh
# Generated from the LFS book: chapter08/libtool.xml
#
# fakeroot's bootstrap runs `libtoolize --install --force` before autoreconf.
# Chapter 8 installs libtool as a package and replaces this copy.
set -e

./configure --prefix=/usr
make
make install
# The book removes the libtool archive; -f keeps a missing file from stopping
# the step.
rm -fv /usr/lib/libtool.la
