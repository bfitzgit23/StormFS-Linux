#!/bin/sh
# Generated from the LFS book: chapter06/ncurses.xml
set -e

mkdir build
pushd build
  ../configure AWK=gawk
  make -C include
  make -C progs tic
popd
./configure --prefix=/usr                \
            --host=$LFS_TGT              \
            --build=$(./config.guess)    \
            --mandir=/usr/share/man      \
            --with-manpage-format=normal \
            --with-shared                \
            --without-normal             \
            --with-cxx-shared            \
            --without-debug              \
            --without-ada                \
            --disable-stripping          \
            AWK=gawk
make
make DESTDIR=$LFS TIC_PATH=$(pwd)/build/progs/tic install
# -f: a second run finds the link from the first one and must replace it,
# not stop with "File exists".
ln -sfv libncursesw.so $LFS/usr/lib/libncurses.so
sed -e 's/^#if.*XOPEN.*$/#if 1/' \
    -i $LFS/usr/include/curses.h
# The book removes the static C++ library here.  --with-cxx-shared installs
# only the shared one, so -f keeps a missing file from stopping the step.
rm -fv $LFS/usr/lib/libncurses++w.a
