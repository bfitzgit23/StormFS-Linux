# Chapter 1: Introduction

## What Linux From Scratch is

Linux From Scratch (LFS) is a book that builds a working Linux system from
source, one package at a time. There is no installer and no distribution
behind it: you compile the C library, the compiler, the shell and every tool
the system needs, in an order the book gives.

The result is small and you know what is in it, because you put it there. The
cost is time. A full build is hours of compiler output, and the first attempt
usually stops somewhere in the middle.

## What this edition changes

This book is the LFS book with **pacman** as the package manager and
**SysVinit** as the init system. It follows
[Linux From Scratch (w/Pacman)](https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/),
the SysVinit edition, and keeps its two changes:

1. **Every package of chapter 8 is a PKGBUILD.** The book's commands run inside
   `build()` and `package()`, `makepkg` makes a `.pkg.tar.zst`, the package
   goes into a local repository, and `pacman -S` installs it. The files on the
   disk are the same as with `make install`. What changes is that
   `pacman -Q` lists the package, `pacman -R` removes it, and `pacman -Qo`
   says which package owns a file.
2. **The system boots with SysVinit.** The `sysvinit` package supplies
   `/sbin/init`, `shutdown`, `reboot` and `telinit`. The `lfs-bootscripts`
   package supplies `/etc/rc.d/init.d/*` and the `/etc/rc.d/rc*.d/` links.
   There is no systemd anywhere in this book and no unit file is installed.

One more difference is the version set. The recipes are the book's own
PKGBUILDs, but the version, URL and checksum values come from the current LFS
development book. That is why this system has glibc 2.44, gcc 16.2.0,
binutils 2.47 and kernel 7.3.8, and not the March 2025 versions.

## The tree

The book is not a set of text files you copy by hand. The commands live in
`../lfs-scripts`, and one driver runs them in order:

| Path | Contents |
|---|---|
| `bootstrap.sh` | the driver: sources, toolchain, base system, rebuild, archive, kernel, ISO |
| `lib/common.sh` | the plumbing the driver sources: paths, the network, downloads, the chroot and the mounts |
| `steps/chapter05`, `steps/chapter06` | the book's commands for the temporary toolchain |
| `steps/chapter07` | the book's commands for the chroot and the temporary tools |
| `steps/chapter08.order`, `steps/chapter09.order` | the order the base system and the bootscripts install in |
| `pkgs/<name>/PKGBUILD` | the book's PKGBUILD for every chapter 7, 8 and 9 package |
| `files/mkpkg` | builds one PKGBUILD, adds it to the local repository, installs it |
| `files/fetch` | makepkg's download agent: wget, curl before wget is built, `cp` for a local source |
| `files/pacman.conf` | `/etc/pacman.conf`, with the repository `[lfs]` at `/srv/pacman/repos/lfs` |
| `files/makepkg.conf` | `/etc/makepkg.conf` from the book |
| `files/sources.list` | every source and patch of the book, with an md5 each |

The original `lfs-scripts` built packages with CRUX `pkgutils` and `prt-get`.
This tree uses `makepkg` and `pacman`, so the port recipes are gone and the
PKGBUILDs take their place.

## How to read this book

Parts II to IV follow the build, in the order the driver runs it:

* **Part II** prepares the host, downloads the sources and sets the
  environment.
* **Part III** builds the cross toolchain and the temporary tools, as a normal
  user inside `$LFS`.
* **Part IV** enters the chroot, installs pacman, then builds the real system,
  configures it, makes it bootable and archives it.

Part V is reference material: the bugs in the book that this tree repairs, the
errors you are most likely to see, and the package list.

Commands are marked so you know who runs them:

```sh
$ ./bootstrap.sh sources        # your own user
# ./bootstrap.sh 2              # root
```

A command without a prompt runs as whoever you already are in that step.

## What you need

* A host Linux system with the tools of chapter 3, and a compiler that can
  build a compiler.
* A spare partition, or a file that holds a filesystem, of about 30 GB. The
  sources take another 5 GB.
* Root access, or the ability to mount and chroot. The build writes to
  `/mnt/lfs` as root from stage 2 on.
* Patience. The temporary toolchain is the slow part, and every package is
  built twice: once for the toolchain, once for the system.

## Status

No stage of this book has been built end to end on the machine that wrote it.
The recipes pass `bash -n`, the step scripts pass `sh -n`, and every URL and
md5 in `files/sources.list` was checked against the downloaded file. That is
all. A full build needs root, a spare partition and hours of time, and the
tree has never had them.

Read every command as a plan. When one fails, the error message is the
authority, and [Chapter 16](16-troubleshooting.md) lists the ones you are most
likely to meet.

## Where to go next

Two books follow this one:

* `../blfs-pacman` adds the desktop, the applications, Qt6, the 32-bit runtime,
  Calamares and the install ISO, in the same style as this book.
* `../blfs-book` covers the same tree group by group, with more detail per
  package.

The base system this book builds is enough for both.
