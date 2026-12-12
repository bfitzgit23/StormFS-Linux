#!/bin/sh
# Generated from the LFS book: chapter07/bzip2.xml
set -e

# A tree left by an earlier attempt holds objects built without -fPIC, and
# make -f Makefile-libbz2_so then reuses them: the shared link fails with
# "relocation ... can not be used when making a shared object".  Start clean.
rm -f ./*.o libbz2.so.1.0.8 libbz2.so.1.0 bzip2-shared

sed -i 's@\(ln -s -f \)$(PREFIX)/bin/@\1@' Makefile
make -f Makefile-libbz2_so
make clean
make
make PREFIX=/usr install
cp -av libbz2.so.* /usr/lib
# -f: an earlier attempt, or make install, already left this link.
ln -sfv libbz2.so.1.0.8 /usr/lib/libbz2.so
cp -v bzip2-shared /usr/bin/bzip2
for i in /usr/bin/{bzcat,bunzip2}; do
  ln -sfv bzip2 $i
done
rm -fv /usr/lib/libbz2.a
