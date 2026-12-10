# Chapter 9: Multilib: the 32-bit Runtime

A 64-bit-only system cannot run 32-bit programs. Some programs in this book
need to: Wine builds both halves, the NVIDIA driver ships 32-bit GL and CUDA
libraries, and a few commercial binaries are 32-bit only.

Multilib adds a second C library and a second copy of the libraries those
programs link, under `/usr/lib32`, next to the 64-bit ones in `/usr/lib`.

## Step 1: a multilib compiler in the base

The base gcc is built with `--disable-multilib` by default. Without 32-bit
support, `gcc -m32` fails at the first 32-bit package, hours into the build.

Rebuild gcc with the flag on, from the base stages:

```sh
# LFS_MULTILIB=1 ./blfs-scripts/blfs.sh base 2
```

That changes the gcc recipe to:

```text
--enable-multilib --with-multilib-list=m32,m64
```

so `make install` also installs the 32-bit libgcc and the 32-bit startup
files. Test it inside the target:

```sh
# chroot "$LFS" sh -c 'echo "int main(void){return 0;}" > /tmp/t.c &&
	gcc -m32 /tmp/t.c -o /tmp/t && /tmp/t && echo m32 ok'
m32 ok
```

A second useful check, which prints the directory the 32-bit support comes
from:

```sh
# chroot "$LFS" gcc -m32 -print-libgcc-file-name
/usr/lib/gcc/x86_64-lfs-linux-gnu/16.2.0/32/libgcc.a
```

The `/32/` in the path is the sign that the build is multilib.

## Step 2: the 32-bit C library

```sh
# MULTILIB=1 ./blfs-scripts/blfs.sh multilib
```

`blfs.sh` skips this group unless `MULTILIB=1`:

```text
skip group multilib (MULTILIB=0)
```

The first package is `lib32-glibc`, hand-written in `pkgs/lib32-glibc`. It is a
second configure pass of the same tarball as the base glibc, with a different
host triple, a different library directory and a custom loader path:

```sh
CC="gcc -m32" ../configure --host=i686-pc-linux-gnu \
	--prefix=/usr --libdir=/usr/lib32 \
	libc_cv_slibdir=/usr/lib32 libc_cv_rtlddir=/usr/lib32
```

Three details matter:

* **The version must match the 64-bit glibc exactly.** Both halves come from
  one tarball, 2.44.
* **Only the runtime is kept.** `package()` removes `/usr/bin`, `/usr/sbin`,
  `/usr/include` and `/usr/share` from the staged tree, because installing them
  would overwrite or shadow the 64-bit files.
* **The loader must exist at the path 32-bit binaries record.** The recipe
  creates `/usr/lib32/ld-linux.so.2`, and adds `/usr/lib32` to
  `/etc/ld.so.conf.d/lib32.conf`, so the 64-bit `ldconfig` indexes both
  directories.

Check it:

```sh
# chroot "$LFS" file /usr/lib32/libc.so.6
/usr/lib32/libc.so.6: ELF 32-bit LSB shared object, Intel 80386, ...
# chroot "$LFS" ls /usr/lib32/ld-linux.so.2
```

## Step 3: the 22 libraries

`manifest/lib32.conf` holds the rows. Each one is the same version and the same
tarball as its 64-bit partner, so both halves come from one source and a bump
touches one row in each table.

| Part | Rows |
|---|---|
| base libraries | `lib32-zlib`, `lib32-libpng`, `lib32-expat`, `lib32-libffi`, `lib32-pcre2` |
| GLib | `lib32-glib` |
| fonts | `lib32-freetype2`, `lib32-fontconfig` |
| X client libraries | `lib32-libXau`, `lib32-libXdmcp`, `lib32-libxcb`, `lib32-libX11`, `lib32-libXext`, `lib32-libXrender`, `lib32-libXfixes`, `lib32-libXi`, `lib32-libXtst`, `lib32-libXrandr`, `lib32-libXcursor`, `lib32-libXinerama`, `lib32-libXcomposite`, `lib32-libXdamage` |

`zlib`, `libffi` and `pcre2` use the LFS base versions, not the x11 table
versions, because the base is what the 64-bit side was built against. The X
protocol packages (`xorgproto`, `xtrans`, `xcb-proto`) are not repeated: 32-bit
and 64-bit builds use the same headers and the same `.pc` files.

The build environment comes from field 8 of each row:

```text
CFLAGS="-m32 -O2 -fPIC" CXXFLAGS="-m32 -O2 -fPIC" LDFLAGS="-m32" PKG_CONFIG_PATH=/usr/lib32/pkgconfig
```

`PKG_CONFIG_PATH` matters: without it, a 32-bit configure step finds the
64-bit `.pc` file and links a 64-bit library into a 32-bit program.

## `lib32-glib`

GLib is the one row whose configure options differ from the rest. It builds
with meson, where `--libdir` is a name relative to the prefix, not a full
path:

```text
--libdir=lib32 -Dintrospection=disabled -Dtests=false -Dlibmount=disabled -Dselinux=disabled
```

`libmount` and `selinux` are off so the 32-bit build needs no 32-bit
util-linux and no 32-bit libselinux. `introspection` and `tests` are off to
keep the build short: nothing 32-bit here needs GObject introspection data.

Its dependencies are only `lib32-zlib`, `lib32-libffi` and `lib32-pcre2`,
which is what the GLib page lists as required.

## `lib32-nvidia-utils`

The last line of the group:

```text
multilib|lib32-nvidia-utils|pkgs
```

It copies the 32-bit GL, EGL and CUDA libraries out of the same NVIDIA `.run`
file that `pkgs/nvidia` extracts, links their SONAMEs, writes the 32-bit glvnd
JSON, and runs `ldconfig` after install. It depends on `nvidia` and
`lib32-glibc`, and it is why the `drivers` group runs before `multilib`.

Skip it when the machine has no NVIDIA card: comment the line in
`manifest/blfs.conf`, or build the group with the package removed from
`state/build.state`.

## Checking the whole runtime

```sh
# chroot "$LFS" ls /usr/lib32/libc.so.6 /usr/lib32/libz.so.1 /usr/lib32/libGL.so.1
# chroot "$LFS" ldconfig -p | grep -c '/usr/lib32/'
```

A 32-bit program that runs is the real test. PlayOnLinux's `wine` is the
easiest one in this tree:

```sh
# chroot "$LFS" wine --version
```

## What goes wrong

| Message | Cause |
|---|---|
| `gcc: error: unrecognized command-line option '-m32'` | the base gcc has no multilib; rebuild the base with `LFS_MULTILIB=1` |
| `cannot find -lc` during `lib32-zlib` | `lib32-glibc` did not install, or `/usr/lib32` is not in the loader path |
| a 32-bit library links a 64-bit dependency | `PKG_CONFIG_PATH` lost `/usr/lib32/pkgconfig` |
| `wrong ELF class: ELFCLASS64` at run time | a 64-bit library was installed into `/usr/lib32` |
| `nvidia: package not found` in this group | the `drivers` group did not run first |

## Next

The next part of the book covers the desktop: XFCE, LightDM and the
applications.
