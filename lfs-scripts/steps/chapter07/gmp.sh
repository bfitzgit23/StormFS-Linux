#!/bin/sh
# Generated from the LFS book: chapter07/gmp.xml
set -e

# The generator left the book's placeholder in place.  The line read
#   ABI=32 ./configure ...
# and configure then stopped with
#   configure: error: /bin/sh ./config.sub ... failed
#   Invalid configuration '...': machine '...-unknown' not recognized
# because it was given the three dots as a configuration name.  The book has no
# such line for x86_64 (ABI=32 is for a 32-bit build), and the cp lines below
# replace config.guess and config.sub with the FSF versions before ./configure
# runs.
cp -v configfsf.guess config.guess
cp -v configfsf.sub   config.sub
# gcc 16 defaults to C23, where `void g(){}` declares a function with no
# parameters.  One of gmp's configure tests calls g() with six arguments, so
# the compile fails with "too many arguments to function 'g'" and configure
# then reports "could not find a working compiler".  gmp uses a CFLAGS from the
# environment as it is, without adding its own, so build it as C17.
CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr               \
            --enable-cxx                \
            --disable-static            \
            --build=x86_64-pc-linux-gnu \
            --docdir=/usr/share/doc/gmp-6.3.0
sed -i -e 's/ -shared / -Wl,-O1,--as-needed\0/g' libtool
make
make html
make install
make install-html
