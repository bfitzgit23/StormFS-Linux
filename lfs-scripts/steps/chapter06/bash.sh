#!/bin/sh
# Generated from the LFS book: chapter06/bash.xml
set -e

./configure --prefix=/usr                      \
            --build=$(sh support/config.guess) \
            --host=$LFS_TGT                    \
            --without-bash-malloc
make
make DESTDIR=$LFS install
# -f: a link left by an earlier run is replaced, not refused.
ln -sfv bash $LFS/bin/sh
