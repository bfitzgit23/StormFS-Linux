#!/bin/sh
# Generated from the LFS book: chapter07/pacman-contrib.xml
set -e

./autogen.sh
./configure --prefix=/usr     \
            --disable-doc     \
            --sysconfdir=/etc \
            --localstatedir=/var
make
make install
rm -rf /usr/lib/systemd/
