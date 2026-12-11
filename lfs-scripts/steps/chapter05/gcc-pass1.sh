#!/bin/sh
# Generated from the LFS book: chapter05/gcc-pass1.xml
set -e

# The book names the archives with their versions; take whatever the sources
# directory holds (mpc ships .tar.xz now, the book still says .tar.gz).
for _p in mpfr gmp mpc; do
  _t=$(ls ../$_p-*.tar.* 2>/dev/null | head -n1)
  if [ -z "$_t" ]; then
    echo "gcc-pass1: no ../$_p-*.tar.* next to the gcc source" >&2
    exit 1
  fi
  # A previous attempt may have left $_p and its unpacked directory behind.
  # mv would then put one inside the other; clear both first.
  _d=$(tar -tf "$_t" | head -n1 | cut -d/ -f1)
  rm -rf "$_d" "$_p"
  tar -xf "$_t"
  [ -n "$_d" ] && mv -v "$_d" "$_p"
done
case $(uname -m) in
  x86_64)
    sed -e '/m64=/s/lib64/lib/' \
        -i.orig gcc/config/i386/t-linux64
 ;;
esac
mkdir -v build
cd       build
../configure                  \
    --target=$LFS_TGT         \
    --prefix=$LFS/tools       \
    --with-glibc-version=2.44 \
    --with-sysroot=$LFS       \
    --with-newlib             \
    --without-headers         \
    --enable-default-pie      \
    --enable-default-ssp      \
    --disable-nls             \
    --disable-shared          \
    --disable-multilib        \
    --disable-threads         \
    --disable-libatomic       \
    --disable-libgomp         \
    --disable-libquadmath     \
    --disable-libssp          \
    --disable-libvtv          \
    --disable-libstdcxx       \
    --enable-languages=c,c++
make
make install
cd ..
cat gcc/limitx.h gcc/glimits.h gcc/limity.h > \
  `dirname $($LFS_TGT-gcc -print-libgcc-file-name)`/include/limits.h
