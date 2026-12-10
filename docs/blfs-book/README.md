# StormFS Linux BLFS Book

The Beyond Linux From Scratch book for StormFS: how to add the desktop, the
applications and the 32-bit runtime to a Linux From Scratch base that uses
**pacman** and **SysVinit**, and how to turn the result into an install ISO.

> **Base:** LFS 13.1 style system built by `../lfs-scripts` — glibc 2.44,
> gcc 16.2.0, kernel 7.3.8
> **Package manager:** pacman, with `.pkg.tar.zst` packages built by `makepkg`
> **Init system:** SysVinit bootscripts
> **Driver:** `../blfs-scripts/blfs.sh`

## Table of Contents

1. [Introduction](chapters/01-introduction.md)
2. [Preparing the Host and the Target](chapters/02-preparing-host-and-target.md)
3. [Package Management with pacman](chapters/03-package-management.md)
4. [Manifests and Generated Ports](chapters/04-manifests-and-ports.md)
5. [X11 and the GTK3 Stack](chapters/05-x11-and-gtk3.md)
6. [Multilib and the 32-bit Runtime](chapters/06-multilib.md)
7. [XFCE and LightDM](chapters/07-xfce-and-lightdm.md)
8. [Applications and Binary Packages](chapters/08-applications.md)
9. [Qt6 Base](chapters/09-qt6.md)
10. [The Supplemental LFS Set](chapters/10-slfs.md)
11. [The Calamares Installer](chapters/11-calamares.md)
12. [The Live ISO](chapters/12-live-iso.md)
13. [Kernel, Firmware and Initramfs](chapters/13-kernel-and-initramfs.md)
14. [Troubleshooting](chapters/14-troubleshooting.md)
15. [Package Reference](chapters/15-package-reference.md)

## About This Book

The BLFS book tells you to run `./configure && make && make install`. That
works, and it leaves the package outside the package manager: you cannot list
it, remove it, or see which files it owns. This book wraps the same build in a
PKGBUILD, so pacman installs, upgrades and removes the result. Configure
options and installed files are the same; only the bookkeeping changes.

The tree has three parts:

* `../lfs-scripts` builds the base system, its kernel and its bootloader.
* `../blfs-scripts` builds everything after that: the X11 stack, XFCE, the
  applications, the 32-bit runtime, Qt6, the SLFS set, Calamares and the ISO.
* `../apt-scripts` builds the same packages with dpkg and apt instead of
  pacman. [The companion book](../apt-book/README.md) covers it.

## Conventions

- Commands that need root are prefixed with `#`
- Commands that do not are prefixed with `$`
- Commands run from the `blfs-scripts` directory unless a path says otherwise
- Package versions are noted where they matter to the build

## Prerequisites

- A finished LFS base at `/mnt/lfs` (`../lfs-scripts/bootstrap.sh`)
- 8 GB RAM and 60 GB free disk space for the full set
- Network access while building: cargo fetches crates, and every tarball is
  downloaded from the URL in the manifest
- Host tools: `./blfs.sh host --install` finds and installs them on any
  distribution

## Status

No package in this tree has been compiled on the machine that wrote it. URLs
and sha256 values were checked, and the generated recipes and the build order
are verified, but every command here is a plan until it runs on a real target.

## Building the book

```sh
cd docs/blfs-book
make              # html/book.html and html/index.html
make chunks       # one HTML page per chapter
make wget-list    # collect every source URL from the manifests
```

This needs `python3` and its `markdown` package.
