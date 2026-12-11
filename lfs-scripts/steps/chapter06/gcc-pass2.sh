#!/bin/sh
# Generated from the LFS book: chapter06/gcc-pass2.xml
set -e

patch -Np1 -i ../
# Take the archives that are in the sources directory, whatever the version
# and extension (mpc ships .tar.xz now).
for _p in mpfr gmp mpc; do
  _t=$(ls ../$_p-*.tar.* 2>/dev/null | head -n1)
  if [ -z "$_t" ]; then
    echo "gcc-pass2: no ../$_p-*.tar.* next to the gcc source" >&2
    exit 1
  fi
  tar -xf "$_t"
  _d=$(tar -tf "$_t" | head -n1 | cut -d/ -f1)
  [ -n "$_d" ] && mv -v "$_d" "$_p"
done
case $(uname -m) in
  x86_64)
    sed -e '/m64=/s/lib64/lib/' \
        -i.orig gcc/config/i386/t-linux64
  ;;
esac
sed '/thread_header =/s/@.*@/gthr-posix.h/' \
    -i libgcc/Makefile.in libstdc++-v3/include/Makefile.in
mkdir -v build
cd       build
../configure                                       \
    --build=$(../config.guess)                     \
    --host=$LFS_TGT                                \
    --target=$LFS_TGT                              \
    LDFLAGS_FOR_TARGET=-L$PWD/$LFS_TGT/libgcc      \
    --prefix=/usr                                  \
    --with-build-sysroot=$LFS                      \
    --enable-default-pie                           \
    --enable-default-ssp                           \
    --disable-nls                                  \
    --disable-multilib                             \
    --disable-libatomic                            \
    --disable-libgomp                              \
    --disable-libquadmath                          \
    --disable-libsanitizer                         \
    --disable-libssp                               \
    --disable-libvtv                               \
    --enable-languages=c,c++
make
make DESTDIR=$LFS install
ln -sv gcc $LFS/usr/bin/cc
