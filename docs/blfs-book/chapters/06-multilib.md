# Chapter 6: Multilib and the 32-bit Runtime

## What multilib means here

A 64-bit system can run 32-bit programs only if three things exist:

1. a C compiler that can emit 32-bit code,
2. the 32-bit C library and its dynamic loader (`/usr/lib32/ld-linux.so.2`),
3. a 32-bit copy of every library that program links against.

This tree keeps 32-bit files in `/usr/lib32` and gives every 32-bit package the
`lib32-` prefix. Nothing overwrites a 64-bit file, so both ABIs live side by
side.

## Step 1: a multilib gcc

This is a base decision, not a BLFS one. The base `gcc` is built with
`--disable-multilib` unless you ask for multilib:

```sh
LFS_MULTILIB=1 sudo -E ../lfs-scripts/bootstrap.sh 2
```

Test it:

```sh
printf 'int main(void){return 0;}\n' > /tmp/t.c
gcc -m32 /tmp/t.c -o /tmp/t && /tmp/t && echo ok
```

`gcc -m32` failing with `cannot find -lgcc` means the compiler has no 32-bit
runtime. Do not continue with the group: nothing below can work.

## Step 2: the 32-bit C library

```sh
sudo MULTILIB=1 ./blfs.sh multilib
```

`pkgs/lib32-glibc` is a second configure pass of the same glibc 2.44 the base
was built with:

```sh
CC="gcc -m32" ../configure --host=i686-pc-linux-gnu \
    --prefix=/usr --libdir=/usr/lib32 \
    libc_cv_slibdir=/usr/lib32 libc_cv_rtlddir=/usr/lib32
```

Then it keeps only what a 32-bit runtime needs: the libraries in `/usr/lib32`
and the loader. It removes `/usr/bin`, `/usr/include`, `/usr/share`, the static
archives and `ldconfig`, because all of those belong to the 64-bit glibc. It
also writes `/etc/ld.so.conf.d/lib32.conf` so the 64-bit `ldconfig` indexes
`/usr/lib32`.

## Step 3: the 32-bit libraries

`manifest/lib32.conf` holds 22 rows. Each one has the same version and the same
tarball as its 64-bit partner, so both halves come from one source.

| Layer | Packages |
|---|---|
| base libraries | `zlib`, `libpng`, `expat`, `libffi`, `pcre2` |
| GLib | `glib` (gobject, gio, gmodule, gthread) |
| text and fonts | `freetype2`, `fontconfig` |
| X client | `libXau`, `libXdmcp`, `libxcb`, `libX11`, `libXext`, `libXrender`, `libXfixes`, `libXi`, `libXtst`, `libXrandr`, `libXcursor`, `libXinerama`, `libXcomposite`, `libXdamage` |

Three of those rows match the LFS base rather than `x11.conf`, because the base
is what builds them: `zlib` 1.4, `libffi` 3.8.2 and `pcre2` 10.49.

`xorgproto`, `xtrans` and `xcb-proto` are not built twice. They ship headers and
`.pc` files that do not depend on the word size, so the 64-bit packages serve
both builds, and the 32-bit rows add `/usr/lib/pkgconfig` to
`PKG_CONFIG_PATH`:

```sh
PKG_CONFIG_PATH="/usr/lib32/pkgconfig:/usr/lib/pkgconfig"
```

Every 32-bit row exports `CFLAGS`, `CXXFLAGS` and `LDFLAGS` with `-m32` and
passes `--libdir=/usr/lib32`. `lib32-glib` is the one meson package: meson wants
a relative libdir, so its row passes `--libdir=lib32` and turns off the features
that need a 32-bit library the set does not have:

```text
-Dintrospection=disabled -Dtests=false -Dlibmount=disabled -Dselinux=disabled
```

## Order

The group runs after `x11`, because the 32-bit X libraries link against the
64-bit `libxcb` and `libX11` headers and `.pc` files. Within the group the
`depends` column decides the order:

```text
lib32-glibc -> zlib, libpng, expat, libffi, pcre2 -> glib
            -> freetype2 -> fontconfig
            -> libXau, libXdmcp -> libxcb -> libX11 -> libXext, libXrender, ...
```

`./blfs.sh deps multilib` prints the resolved order.

## Test it

```sh
# the loader exists and knows where the libraries are
ls /mnt/lfs/usr/lib32/ld-linux.so.2
sudo chroot /mnt/lfs ldconfig -p | grep lib32

# a 32-bit program runs
sudo chroot /mnt/lfs /usr/lib32/ld-linux.so.2 --list /usr/lib32/libglib-2.0.so.0
sudo chroot /mnt/lfs pkg-config --modversion glib-2.0   # with the 32-bit path
```

`PKG_CONFIG_PATH=/usr/lib32/pkgconfig pkg-config --libs glib-2.0` must print
`-L/usr/lib32`. If it prints `-L/usr/lib`, the 32-bit `.pc` file is missing and
the package installed to the wrong libdir.

## What is still missing

The set covers what Wine, Steam and the 32-bit NVIDIA libraries ask for first.
It does not cover:

* `lib32-alsa-lib`, `lib32-libpulse`, `lib32-libvorbis` and the rest of the
  32-bit audio stack,
* `lib32-gtk3` and its dependencies, for 32-bit GTK applications,
* `lib32-libdrm` and `lib32-mesa`, for 32-bit 3D.

Add a row to `manifest/lib32.conf` (same tarball as the 64-bit package, `-m32`
flags, `--libdir=/usr/lib32`) and it joins the group in dependency order.

## The one thing that catches everybody

`./blfs.sh multilib` builds nothing when `MULTILIB` is not 1:

```sh
skip group multilib (MULTILIB=0)
```

That is deliberate: a 64-bit-only base must not attempt a 32-bit build. Use
`MULTILIB=1` on the command line, or `multilib` from the menu, which sets it.
