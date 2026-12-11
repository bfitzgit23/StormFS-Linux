#!/bin/sh
# Generated from the LFS book: chapter08/automake.xml
#
# fakeroot's bootstrap runs autoreconf, which needs automake.  Chapter 8
# installs automake as a package and replaces this copy.
set -e

./configure --prefix=/usr --docdir=/usr/share/doc/automake-1.20
make
make install
