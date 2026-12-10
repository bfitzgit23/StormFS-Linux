# Chapter 7: Multilib with dpkg

## The setup

A 32-bit program needs three things: a compiler that emits 32-bit code, the
32-bit C library and loader, and a 32-bit copy of every library it links
against.

The compiler comes from the base build and is not optional:

```sh
LFS_MULTILIB=1 sudo -E ../lfs-scripts/bootstrap.sh 2
printf 'int main(void){return 0;}\n' > /tmp/t.c
gcc -m32 -o /tmp/t /tmp/t.c && /tmp/t && echo "32-bit ok"
```

If that fails, stop. Nothing in this chapter can work without it.

## lib32-glibc

```sh
sudo MULTILIB=1 ./apt.sh multilib
```

`pkgs/lib32-glibc/build.sh` is a second configure pass of the same glibc 2.44:

```sh
CC="gcc -m32" ../configure --host=i686-pc-linux-gnu \
    --prefix=/usr --libdir=/usr/lib32 \
    libc_cv_slibdir=/usr/lib32 libc_cv_rtlddir=/usr/lib32
```

Then it removes everything that belongs to the 64-bit glibc: `/usr/bin`,
`/usr/sbin`, `/usr/include`, `/usr/share`, the static archives and `ldconfig`.
It keeps the libraries and the loader in `/usr/lib32`, writes
`/etc/ld.so.conf.d/lib32.conf` and runs `/sbin/ldconfig` from its postinst.

The package is `Architecture: i386` and keeps its name. That is a deliberate
departure from Debian multiarch; see [Chapter 2](02-deb-package-format.md).

## The 32-bit libraries

`manifest/lib32.conf` holds 22 rows, shared with the pacman tree. Each row has
the same version and the same tarball as its 64-bit partner.

| Layer | Packages |
|---|---|
| base | `zlib` 1.4, `libpng`, `expat`, `libffi` 3.8.2, `pcre2` 10.49 |
| GLib | `glib` 2.90.2 (gobject, gio, gmodule, gthread) |
| text | `freetype2`, `fontconfig` |
| X client | `libXau`, `libXdmcp`, `libxcb`, `libX11`, `libXext`, `libXrender`, `libXfixes`, `libXi`, `libXtst`, `libXrandr`, `libXcursor`, `libXinerama`, `libXcomposite`, `libXdamage` |

Three rows match the LFS base rather than `x11.conf`, because the base builds
those libraries: `zlib`, `libffi` and `pcre2`.

`xorgproto`, `xtrans` and `xcb-proto` are not built twice. Their headers and
`.pc` files do not depend on the word size, so every 32-bit row also searches
the 64-bit pkg-config path:

```sh
PKG_CONFIG_PATH="/usr/lib32/pkgconfig:/usr/lib/pkgconfig"
```

## Why lib32-glib matters

Wine's MSI code, its shell32 implementation and a long list of 32-bit tools
need GObject and GLib. Without a 32-bit GLib they fail at load time with a
missing `libglib-2.0.so.0`.

Its row turns off the features that would need a 32-bit library the set does not
have:

```text
-Dintrospection=disabled -Dtests=false -Dlibmount=disabled -Dselinux=disabled
```

`libmount` is part of util-linux; a 32-bit copy is not built here. Turning it
off removes the mount-point API from the 32-bit `gio`, which nothing in this set
uses.

## Order

The group runs after `x11`, because the 32-bit X libraries link against the
64-bit `libxcb` and `libX11` headers. Inside the group the `depends` column
decides:

```text
lib32-glibc -> zlib, libpng, expat, libffi, pcre2 -> glib
            -> freetype2 -> fontconfig
            -> libXau, libXdmcp -> libxcb -> libX11 -> the extension libraries
```

```sh
./apt.sh deps multilib
```

## Test it

```sh
chroot /mnt/lfs ls -l /usr/lib32/ld-linux.so.2
chroot /mnt/lfs ldconfig -p | grep -c /usr/lib32
chroot /mnt/lfs /usr/lib32/ld-linux.so.2 --list /usr/lib32/libglib-2.0.so.0
PKG_CONFIG_PATH=/usr/lib32/pkgconfig chroot /mnt/lfs pkg-config --libs glib-2.0
```

The last command must print `-L/usr/lib32`. If it prints `-L/usr/lib`, the
32-bit `.pc` file went to the wrong libdir: the row passed an absolute
`--libdir` to a meson build.

## What is missing

The set covers the first wave of 32-bit needs. It does not cover:

* `lib32-alsa-lib`, `lib32-libpulse` and the rest of the 32-bit audio stack,
* `lib32-gtk3` for 32-bit GTK applications,
* `lib32-libdrm` and `lib32-mesa` for 32-bit 3D.

Add a row to `manifest/lib32.conf` with the same tarball as the 64-bit package,
`-m32` in the build environment and `--libdir=/usr/lib32`. Run `./apt.sh ports`
and the group, in dependency order.

## One difference from the pacman tree

The pacman tree has a single `lib32-runtime` manifest entry; this tree has the
same entry plus the hand-written `lib32-glibc` before it, because a generated
port cannot express the second configure pass. The result on disk is identical:
`/usr/lib32` holds the same libraries in both trees.
