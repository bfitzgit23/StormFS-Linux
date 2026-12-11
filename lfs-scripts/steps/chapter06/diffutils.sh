#!/bin/sh
# Generated from the LFS book: chapter06/diffutils.xml
set -e

# This gnulib check guesses "yes" for Linux and then still tries to run a test
# program, which cannot work under --host=$LFS_TGT.  Give it the guess.
gl_cv_func_strcasecmp_works=yes \
./configure --prefix=/usr   \
            --host=$LFS_TGT \
            --build=$(./build-aux/config.guess)
make
make DESTDIR=$LFS install
