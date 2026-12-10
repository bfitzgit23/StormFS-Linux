# Chapter 6: Compiling a Cross-Toolchain

## Why a cross compiler

The host's compiler links against the host's C library. A program built with
it runs on the host, and that is fine until you want a program that runs on
the target instead. If you used the host compiler for the base system, every
package would be built against the wrong C library headers, and the system
would break in the chroot in ways that look like random failures.

Chapter 5 therefore builds a **cross compiler**: a `gcc` that runs on the host
and produces binaries for `$LFS_TGT`, using the headers and the C library you
put in `$LFS`.

## The order

`steps/chapter05.order` has five entries, and the order cannot change:

```text
binutils-pass1
gcc-pass1
linux-headers
glibc
libstdc++
```

| Step | What it builds | Where it goes |
|---|---|---|
| `binutils-pass1` | `ld`, `as`, `ar` and the rest of the binary utilities, for the target | `$LFS/tools` |
| `gcc-pass1` | a C and C++ compiler with no C library of its own (`--without-headers`) | `$LFS/tools` |
| `linux-headers` | the kernel's user-space headers | `$LFS/usr/include` |
| `glibc` | the C library the target will use | `$LFS/usr/lib`, `$LFS/lib` |
| `libstdc++` | the C++ runtime, from the `gcc` source tree | `$LFS/usr/lib` |

The reason is circular: a compiler needs a C library to link, a C library needs
a compiler to build. The book breaks the circle in the standard way — build a
compiler with no library, use it to build the library, then build the C++
runtime against that library.

## binutils pass 1

```sh
mkdir -v build
cd       build
../configure --prefix=$LFS/tools \
             --with-sysroot=$LFS \
             --target=$LFS_TGT   \
             --disable-nls       \
             --enable-gprofng=no \
             --disable-werror    \
             --enable-new-dtags  \
             --enable-default-hash-style=gnu
make
make install
```

`--prefix=$LFS/tools` keeps the toolchain on the host side, out of the system.
`--with-sysroot=$LFS` makes the linker look for libraries under `$LFS`.
`--target=$LFS_TGT` names the triple it builds for. `--disable-werror` matters
more than it looks: a newer host compiler warns about something in binutils,
and with `-Werror` that warning becomes a failed build.

## gcc pass 1

The step first moves three libraries into the `gcc` tree, because `gcc`
refuses to build them as separate packages:

```sh
tar -xf ../mpfr-4.2.2.tar.xz && mv -v mpfr-4.2.2 mpfr
tar -xf ../gmp-6.3.0.tar.xz   && mv -v gmp-6.3.0 gmp
tar -xf ../mpc-1.4.1.tar.gz   && mv -v mpc-1.4.1 mpc
```

Then it patches the 64-bit library name and configures:

```sh
sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64

../configure --target=$LFS_TGT --prefix=$LFS/tools \
    --with-glibc-version=2.44 --with-sysroot=$LFS \
    --with-newlib --without-headers \
    --enable-default-pie --enable-default-ssp \
    --disable-nls --disable-shared --disable-multilib \
    --disable-threads --disable-libatomic --disable-libgomp \
    --disable-libquadmath --disable-libssp --disable-libvtv \
    --disable-libstdcxx --enable-languages=c,c++
```

The flags you should not change:

* `--without-headers` and `--with-newlib`: the C library does not exist yet.
* `--disable-shared`: there is nothing to link a shared library against.
* `--disable-threads` and the `--disable-lib*`: those parts need the C library.
* `--enable-languages=c,c++`: the book builds two front ends. A full Arch-style
  `gcc` package builds every language and needs a previous `gcc` to do it.

The last command of the step writes a combined `limits.h` into the toolchain's
include directory, because a freestanding compiler has no system one:

```sh
cat gcc/limitx.h gcc/glimits.h gcc/limity.h > \
  `dirname $($LFS_TGT-gcc -print-libgcc-file-name)`/include/limits.h
```

## Kernel headers

```sh
make mrproper
make headers
find usr/include -type f ! -name '*.h' -delete
```

`make mrproper` resets the kernel tree, `make headers` produces a clean
user-space set, and the `find` removes everything that is not a header.

**Known gap in this tree.** The book then copies the result with
`cp -rv usr/include $LFS/usr`, and the generated step here stops before that
line. The `glibc` step configures with `--with-headers=$LFS/usr/include`, so
on a fresh target the copy must be made by hand:

```sh
$ cd $LFS/sources/linux-7.3.8
$ cp -rv usr/include $LFS/usr
```

Check with `ls $LFS/usr/include/linux/limits.h`. If the file is missing,
`glibc` fails at configure with a message about `--with-headers`.

## glibc

```sh
patch -Np1 -i ../glibc-2.44-fhs-1.patch
mkdir -v build && cd build
echo "rootsbindir=/usr/sbin" > configparms
../configure --prefix=/usr --host=$LFS_TGT \
    --build=$(../scripts/config.guess) \
    --enable-kernel=5.10 --with-headers=$LFS/usr/include \
    --disable-nscd libc_cv_slibdir=/usr/lib
make
make DESTDIR=$LFS install
```

Three details:

* `libc_cv_slibdir=/usr/lib` keeps the library in `/usr/lib` instead of
  `/lib64`. The on-disk layout of the finished system depends on it.
* `--enable-kernel=5.10` drops the compatibility code for kernels older than
  5.10. Build for an older kernel only if you mean to run one.
* `make DESTDIR=$LFS install` installs into the target, not the host. Every
  earlier step installed on the host side, in `$LFS/tools`; this one is the
  first that writes the real system.

The step finishes by fixing the `ldd` script and checking that the loader the
compiler records is the one that was installed:

```sh
echo 'int main(){}' | $LFS_TGT-gcc -xc -
readelf -l a.out | grep ld-linux
rm -v a.out
```

You want a line that names `$LFS/lib64/ld-linux-x86-64.so.2` or
`$LFS/lib/ld-linux-x86-64.so.2`, depending on your triple. A "no such file"
error means the C library installed somewhere the linker does not search, and
nothing after this step will work.

## libstdc++

```sh
mkdir -v build && cd build
../libstdc++-v3/configure \
    --host=$LFS_TGT --build=$(../config.guess) \
    --prefix=/usr --disable-multilib --disable-nls \
    --disable-libstdcxx-pch \
    --with-gxx-include-dir=/tools/$LFS_TGT/include/c++/16.2.0
make
make DESTDIR=$LFS install
rm -v $LFS/usr/lib/lib{stdc++{,exp,fs},supc++}.la
```

`--with-gxx-include-dir` points at the includes that `gcc` pass 1 installed.
The `.la` removal is not cosmetic: libtool files name absolute paths from the
build machine, and a package built later would use them.

## Running the steps

`./bootstrap.sh 1` runs chapter 5 and then chapter 6, unpacking each tarball
and running the step inside it. To run one step by hand, do what the driver
does:

```sh
$ export LFS=/mnt/lfs LFS_TGT=x86_64-lfs-linux-gnu
$ export PATH=$LFS/tools/bin:$PATH MAKEFLAGS="-j$(nproc)"
$ cd $LFS/sources
$ tar -xf $LFS/sources/binutils-2.47.tar.xz
$ cd binutils-2.47
$ sh ../<path>/steps/chapter05/binutils-pass1.sh
```

The step scripts use `$LFS` and `$LFS_TGT`, so export both. They also start
with `set -e`, so the first failing command stops the step; the time of the
last output line tells you which command it was.

## What you have when chapter 5 is done

* a compiler that runs on the host and produces target binaries,
* a C library and a C++ runtime in `$LFS`,
* a kernel header set in `$LFS/usr/include`,
* nothing in `$LFS/bin` yet: the shell and the basic tools come from the next
  chapter.
