#!/bin/sh
# Generated from the LFS book: chapter07/gmp.xml
set -e

ABI=32 ./configure ...
cp -v configfsf.guess config.guess
cp -v configfsf.sub   config.sub
./configure --prefix=/usr               \
            --enable-cxx                \
            --disable-static            \
            --build=x86_64-pc-linux-gnu \
            --docdir=/usr/share/doc/gmp-6.3.0
sed -i -e 's/ -shared / -Wl,-O1,--as-needed\0/g' libtool
make
make html
make install
make install-html
