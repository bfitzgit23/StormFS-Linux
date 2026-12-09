#!/bin/sh
# Generated from the LFS book: chapter07/libffi.xml
set -e

case $(uname -m) in
  x86_64)
    chost="x86-64"
  ;;
  *)
    chost="i686"
  ;;
esac
./configure --prefix=/usr               \
            --disable-static            \
	    --disable-exec-static-tramp \
            --with-gcc-arch=${chost}
make
make install
