#!/bin/sh
# Generated from the LFS book: chapter05/glibc.xml
set -e

case $(uname -m) in
    i?86)   ln -sfv ld-linux.so.2 $LFS/lib/ld-lsb.so.3
    ;;
    x86_64) ln -sfv ../lib/ld-linux-x86-64.so.2 $LFS/lib64
            ln -sfv ../lib/ld-linux-x86-64.so.2 $LFS/lib64/ld-lsb-x86-64.so.3
    ;;
esac
patch -Np1 -i ../glibc-2.44-fhs-1.patch
mkdir -v build
cd       build
echo "rootsbindir=/usr/sbin" > configparms
../configure                             \
      --prefix=/usr                      \
      --host=$LFS_TGT                    \
      --build=$(../scripts/config.guess) \
      --enable-kernel=5.10               \
      --with-headers=$LFS/usr/include    \
      --disable-nscd                     \
      libc_cv_slibdir=/usr/lib
make
make DESTDIR=$LFS install
sed '/RTLDLIST=/s@/usr@@g' -i $LFS/usr/bin/ldd
echo 'int main(){}' | $LFS_TGT-gcc -xc -
readelf -l a.out | grep ld-linux
rm -v a.out
# LFS 10.0 to 11.3 ran `install-tools/mkheaders` here.  The book dropped it in
# 12.0, and running it now is not harmless: it writes a self-contained
# include-fixed/limits.h, which takes the place of gcc's limits.h and gives
# MB_LEN_MAX 1.  m4 then stops with "Assumed value of MB_LEN_MAX wrong".
# Remove the file instead, so the full limits.h that gcc-pass1 wrote is used.
rm -f "$LFS"/tools/lib/gcc/$LFS_TGT/*/include-fixed/limits.h
