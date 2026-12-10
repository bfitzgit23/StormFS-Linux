# Chapter 13: A 32-bit Runtime: Multilib

The default build is 64-bit only. A machine that must also run 32-bit programs
— Wine, the 32-bit half of the NVIDIA driver, old games and a few proprietary
tools — needs three things: a compiler that can produce 32-bit code, a 32-bit C
library and a set of 32-bit libraries to link against.

This chapter sets the first one. `../blfs-pacman` adds the other two.

## What multilib means here

A multilib gcc can target both `x86_64` and `i686`. It ships two sets of
libraries and startup files:

```text
/usr/lib/gcc/x86_64-pc-linux-gnu/16.2.0/     64-bit
/usr/lib/gcc/x86_64-pc-linux-gnu/16.2.0/32/  32-bit
```

It does not ship a 32-bit glibc. That is deliberate: the LFS base is one set of
packages, and a second C library in `/usr/lib32` is a BLFS step
(`pkgs/lib32-glibc` in `../blfs-scripts`).

## Build gcc with multilib

The switch is one environment variable on the base build:

```sh
LFS_MULTILIB=1 sudo -E ./bootstrap.sh 2
```

`sudo -E` keeps the variable: without it, sudo starts a clean environment and
`LFS_MULTILIB` never reaches the script.

Inside the tree, the variable changes the gcc recipe so the configure line
carries two extra options:

```text
--enable-multilib --with-multilib-list=m32,m64
```

The LFS base gcc is built with `--disable-multilib` by default. With the two
options above, `make install` also installs the 32-bit `libgcc`, the 32-bit
startup files (`crt1.o`, `crti.o`, …) and the 32-bit `libstdc++`.

Everything else in the base build is unchanged. There is one gcc, one glibc,
one binutils; only the compiler's target list grows.

## Check it

In the finished system:

```sh
gcc -m32 -print-libgcc-file-name
```

A 32-bit build prints a path under `.../32/`:

```text
/usr/lib/gcc/x86_64-pc-linux-gnu/16.2.0/32/libgcc.a
```

A 64-bit-only gcc prints the same file without the `/32/` step, and a link test
fails with the real message:

```sh
echo 'int main(void){return 0;}' > /tmp/t.c
gcc -m32 /tmp/t.c -o /tmp/t
```

```text
/usr/bin/ld: cannot find Scrt1.o: No such file or directory
```

That error means the base was built without `LFS_MULTILIB=1`. There is no way
to add multilib to gcc after the fact short of rebuilding gcc; rebuild the base
stage with the variable set.

## The 32-bit libraries

The rest of the runtime comes from `../blfs-pacman`:

```sh
MULTILIB=1 sudo ./blfs-scripts/blfs.sh multilib
```

That group builds:

| Package | What it is |
|---|---|
| `lib32-glibc` | a second glibc configure pass with `CC="gcc -m32"` into `/usr/lib32` |
| `manifest/lib32.conf` | 22 rows: zlib, libpng, expat, libffi, pcre2, GLib, FreeType, fontconfig and the X client libraries |
| `lib32-nvidia-utils` | the 32-bit GL and CUDA libraries from the NVIDIA driver |

Every row keeps the version of its 64-bit partner, so the two ABIs cannot drift
apart. `lib32-glib` builds with meson and takes `--libdir=lib32` (a relative
path, because an absolute one makes meson prepend the prefix).

`lib32-glibc` also writes `/etc/ld.so.conf.d/lib32.conf` with one line:

```text
/usr/lib32
```

The 64-bit `ldconfig` reads that file, so the 32-bit libraries end up in the
loader cache. Without it, a 32-bit program fails at start with
`error while loading shared libraries` even though the file is on disk.

## Order matters

The 32-bit group runs after the 64-bit X11 group, because `lib32-libxcb`,
`lib32-libX11` and the rest link against headers and `pkg-config` files that
the 64-bit group installs. `blfs.sh all` already uses that order; a manual run
of `blfs.sh multilib` before `blfs.sh x11` fails at the first X library.

## Test the runtime

```sh
file /usr/lib32/libc.so.6
ldconfig -p | grep 'libc.so.6 (libc6)'
echo 'int main(void){return 0;}' > /tmp/t.c && gcc -m32 /tmp/t.c -o /tmp/t && /tmp/t
```

The first command says `ELF 32-bit`, the second lists the 32-bit libc in the
cache, and the third builds and runs a 32-bit program end to end.

## Disk and time

The 32-bit C library is small; the X libraries are not. Count on 400 MB and
20 to 40 minutes for the whole group on a fast machine, more on a slow one.

> **Status:** the multilib path has not been built. The variable, the gcc
> options and the 22 rows were checked against the recipes; the build was not
> run, because the machine that wrote this book has no LFS target, no root and
> no 32-bit-capable gcc.
