#!/bin/sh
# Generated from the LFS book: chapter08/autoconf.xml
#
# Chapter 8 installs autoconf as a package, but the fakeroot step runs
# `./bootstrap`, which calls autoreconf, and the chroot has no autotools at
# that point: they arrive in chapter 8, and makepkg cannot run without
# fakeroot.  Build autoconf here so fakeroot can run; chapter 8 then replaces
# it with the package, and mkpkg installs with --overwrite.
set -e

./configure --prefix=/usr
make
make install
