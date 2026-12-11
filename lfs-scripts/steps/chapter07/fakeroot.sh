#!/bin/sh
# Generated from the LFS book: chapter07/fakeroot.xml
set -e

# The release tarball has configure.ac and a bootstrap script, but no
# configure: ./bootstrap runs libtoolize and autoreconf.  The autoconf,
# automake and libtool steps earlier in this order install those tools; without
# them this step stopped at "./configure: No such file or directory".
./bootstrap
./configure --prefix=/usr     \
            --libdir=/usr/lib \
            --disable-static  \
            --with-ipc=sysv
sed '/SUBDIRS/s/doc //' -i Makefile
make
make install
