#!/bin/sh
# Generated from the LFS book: chapter07/nettle.xml
set -e

# nettle installs into /usr/lib64 when /usr/lib64 is a real directory, and this
# tree keeps it as one for the loader (/lib64/ld-linux-x86-64.so.2).  With the
# default libdir the libraries landed in /usr/lib64 and the chmod below stopped
# with "cannot access '/usr/lib/libhogweed.so'".  An explicit --libdir skips
# nettle's own guess.  Clear what the earlier run left in /usr/lib64.
rm -fv /usr/lib64/lib{nettle,hogweed}.so*
rm -f  /usr/lib64/pkgconfig/nettle.pc /usr/lib64/pkgconfig/hogweed.pc
rmdir  /usr/lib64/pkgconfig 2>/dev/null || true
./configure --prefix=/usr --libdir=/usr/lib --disable-static &&
make
make install
chmod   -v   755 /usr/lib/lib{hogweed,nettle}.so
