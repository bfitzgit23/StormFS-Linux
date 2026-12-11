# Chapter 10: Installing Basic System Software

Chapter 7 of the book ends with a chroot that has a working compiler, a shell,
and the tools needed to build the rest. This chapter installs everything else:
the C library's users, the utilities, the bootscripts and the package manager.
After it, the system can start on its own.

In this tree the whole chapter is two files and one command:

| File | Contents |
|---|---|
| `steps/chapter08.order` | the 121 packages of book chapter 8, in build order |
| `steps/chapter09.order` | `udev` and `lfs-bootscripts` |
| `bootstrap.sh 2` | the driver that runs both lists |

## The order file

`steps/chapter08.order` is one package name per line, and `bootstrap.sh` reads
it top to bottom:

```text
rootfs man-pages iana-etc glibc tzdata zlib bzip2 xz lz4 zstd file readline ...
```

The first entries show the rule. `rootfs` writes the empty directory tree every
other package installs into. `glibc` comes before anything that links a C
program. `zlib`, `bzip2`, `xz`, `lz4` and `zstd` come before the tools that
compress their own documentation. The order is the book's chapter 8 order, and
it is a dependency order, not an alphabetical list.

`steps/chapter09.order` is short because the chapter is short:

```text
udev
lfs-bootscripts
```

`udev` fills `/dev` at boot, and `lfs-bootscripts` supplies the scripts that
start and stop services. Both need the base tools, so they come after chapter 8.

## What a chapter 8 PKGBUILD looks like

Open a small one, `pkgs/sysvinit/PKGBUILD`, and the shape is the book's recipe
with pacman metadata on top:

```bash
pkgname="sysvinit"
pkgver="3.14"
pkgrel="1"
pkgdesc="The Sysvinit package contains programs for controlling the startup,
running, and shutdown of the system."
arch=('x86' 'x86_64')
url="https://savannah.nongnu.org/projects/sysvinit"
license=('GPLv2')
options=('emptydirs')
groups=('core')
depends=('glibc' 'rootfs')
makedepends=('binutils' 'coreutils' 'gcc' 'make' 'sed')
backup=('etc/inittab')
source=('https://github.com/slicer69/sysvinit/releases/download/3.14/sysvinit-3.14.tar.xz'
        'https://www.linuxfromscratch.org/patches/lfs/12.3/sysvinit-3.14-consolidated-1.patch')
md5sums=('bc6890b975d19dc9db42d0c7364dd092'
         '3af8fd8e13cad481eeeaa48be4247445')
```

Each array has one job:

| Array | Meaning here |
|---|---|
| `pkgname`, `pkgver`, `pkgrel` | the package name and version that pacman records |
| `pkgdesc` | the description `pacman -Qi` prints |
| `arch` | which machines the package is for |
| `url`, `license` | upstream page and licence |
| `options` | makepkg behaviour; `emptydirs` keeps empty directories |
| `groups` | `core` for the base packages |
| `depends` | what must be installed first; `rootfs` is the directory tree |
| `makedepends` | what the build needs but the package does not |
| `backup` | configuration files pacman keeps when the package is upgraded |
| `source`, `md5sums` | tarball and patches, with the book's checksums |

Then the three functions hold the book's commands:

```bash
prepare() {
        cd "${pkgname}-${pkgver}"
        patch -Np1 -i "${srcdir}/sysvinit-3.14-consolidated-1.patch"
}

build() {
        cd "${pkgname}-${pkgver}"
        make
}

package() {
        cd "${pkgname}-${pkgver}"
        make ROOT="${pkgdir}" install
}
```

`prepare()` patches the source, `build()` compiles it, and `package()` installs
into `${pkgdir}`, the staging directory. Nothing writes to `/` during the
build. `make ROOT=` is the sysvinit Makefile's spelling of `DESTDIR`; other
packages use `DESTDIR="${pkgdir}"`.

A larger recipe does more: `pkgs/glibc/PKGBUILD` patches the tree, writes
`configparms`, configures with `--enable-stack-protector=strong` and
`--disable-nscd`, runs the testsuite with a tolerance for known failures, and
writes `/etc/nsswitch.conf` and `/etc/locale.gen` in `package()`. The configure
line is the book's line; pacman only records the result.

## Running the chapter

```sh
# from the lfs-scripts directory, as root
sudo ./bootstrap.sh 2
```

The stage does five things, in this order:

1. `_mountfs` bind-mounts `/dev` and mounts `proc`, `sysfs` and a `tmpfs` on
   `/run` under `$LFS`.
2. `_seed_target` copies `steps/`, `pkgs/` and `files/` into
   `$LFS/sources/lfs-scripts/` and installs `mkpkg` as `/usr/bin/mkpkg`.
3. It runs the chapter 7 filesystem steps (`changingowner`, `kernfs`,
   `creatingdirs`, `createfiles`) and then the chapter 7 temporary tools. A
   tool with a `steps/chapter07/<name>.sh` script runs that script; a tool
   without one is built as a PKGBUILD, because pacman is installed earlier in
   that chapter.
4. `_install_pkgs steps/chapter08.order` builds and installs all 121 packages
   of chapter 8 in the chroot.
5. `_install_pkgs steps/chapter09.order` adds `udev` and `lfs-bootscripts`.

The chroot is a clean environment each time:

```sh
chroot "$LFS" /usr/bin/env -i \
        HOME=/root TERM=dumb PS1='(lfs chroot) # ' \
        PATH=/usr/bin:/usr/sbin MAKEFLAGS="$MAKEFLAGS_J" \
        /bin/sh -e -c "<command>"
```

`env -i` drops every variable from the host, so the build cannot pick up the
host's `PATH`, `CFLAGS` or locale. `-e` stops the shell at the first failing
command.

## Rebuilding with the system's own toolchain

The book rebuilds chapter 8 after the system is complete, so every package is
built by the compiler it will run with, not by the temporary one:

```sh
sudo ./bootstrap.sh 3
```

Stage 3 mounts the filesystems, runs `_install_pkgs steps/chapter08.order`
again, and unmounts. The packages have the same version and the same name, so
pacman reinstalls them over themselves. `mkpkg` passes `--overwrite '*'`, which
is what makes that work.

Stage 3 is optional. It costs another full chapter 8 build and it changes
nothing you can see, but it removes a class of bugs where a temporary compiler
produced a binary that misbehaves later.

## When one package fails

A failure stops the stage: `_install_pkgs` runs `_chroot` for each package, and
the `-e` flag ends the loop at the first non-zero exit. The output above the
failure names the package:

```text
==> gcc
...
mkpkg: makepkg produced no package for gcc
```

To retry one package without starting the chapter again:

```sh
sudo ./bootstrap.sh 2      # re-mounts and re-seeds, then skips nothing
sudo chroot /mnt/lfs /usr/bin/env -i HOME=/root TERM=dumb \
        PATH=/usr/bin:/usr/sbin /bin/sh -e -c \
        "mkpkg /sources/lfs-scripts/pkgs/gcc"
```

The second command is the same one `mkpkg` uses inside the target, run by hand.
`makepkg -L` left a log in `/sources/gcc/`, and the failed build tree is still
there for the next attempt.

A package that fails with `install file ... not found` names an `.install`
script in its PKGBUILD that the tree does not ship. Check the directory:

```sh
ls lfs-scripts/pkgs/<name>
```

Fix the PKGBUILD or add the file before you retry.

## Check the result

```sh
sudo chroot /mnt/lfs /bin/bash
pacman -Q | wc -l
pacman -Qo /usr/bin/gcc
ls /usr/bin/gcc /usr/bin/pacman /sbin/init
```

The base system is complete when `pacman` knows every package, `gcc` runs, and
`/sbin/init` exists. The next chapter configures it.

> **Status:** no chapter 8 package has been built on the machine that wrote this
> book. The order files, the recipes and the driver are checked; the build is
> not. A full chapter 8 is several hours on a fast machine.
