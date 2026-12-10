# StormFS Beyond Linux From Scratch (with Pacman)

The Beyond Linux From Scratch book for StormFS, written the way
[Linux From Scratch (w/Pacman)](https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/)
writes the base book: a part for each stage, one page per topic, and every
package installed by pacman from a local repository instead of by
`make install`.

> **Base:** the finished system from `../lfs-pacman`, built by `../lfs-scripts`
> — glibc 2.44, gcc 16.2.0, kernel 7.3.8
> **Package manager:** pacman, packages built by `makepkg` as an unprivileged
> user and added with `repo-add`
> **Init system:** SysVinit with the LFS bootscripts
> **Driver:** `../blfs-scripts/blfs.sh`

## Table of Contents

### Part I. Introduction

1. [Introduction](chapters/01-introduction.md)
2. [How to Build BLFS with pacman](chapters/02-how-to-build.md)

### Part II. Preparing for the Build

3. [Preparing the Host and the Target](chapters/03-preparing-host.md)
4. [Manifests and Generated Ports](chapters/04-manifests-and-ports.md)
5. [Groups, Order and Resume](chapters/05-groups-and-order.md)

### Part III. Building the Packages

6. [Kernel Firmware and the Initramfs](chapters/06-kernel-and-initramfs.md)
7. [X11, the Input Stack and GTK3](chapters/07-x11.md)
8. [D-Bus and the Fonts](chapters/08-dbus-and-fonts.md)
9. [Multilib: the 32-bit Runtime](chapters/09-multilib.md)
10. [XFCE and LightDM](chapters/10-xfce-and-lightdm.md)
11. [Applications and Vendor Bundles](chapters/11-applications.md)
12. [Qt6 Base](chapters/12-qt6.md)
13. [The Supplemental LFS Set](chapters/13-slfs.md)

### Part IV. Installer and Image

14. [The Calamares Installer](chapters/14-calamares.md)
15. [The Live ISO](chapters/15-live-iso.md)

### Part V. Reference

16. [Troubleshooting](chapters/16-troubleshooting.md)
17. [Package Reference](chapters/17-package-reference.md)

### Appendix

18. [Step Notes](chapters/18-step-notes.md)

## About This Book

The BLFS book tells you to run `./configure && make && make install`. That
works, and it leaves the package outside the package manager. This book wraps
the same build in a PKGBUILD, so pacman installs, upgrades and removes the
result. Configure options and installed files stay the same; only the
bookkeeping changes.

Ten groups run in a fixed order: `kernel`, `drivers`, `x11`, `multilib`,
`desktop`, `extras`, `qt6`, `slfs`, `installer`. A group needs the groups
before it, and `blfs.sh` refuses to build one that needs a later one.

## Companion Books

| Book | Covers |
|---|---|
| `../lfs-pacman` | the base system this book starts from |
| `../blfs-book` | the same tree, chapter by chapter, with more detail per group |
| `../apt-book` | the same packages built as `.deb` files with dpkg and apt |
| `../lfs-book` | an older base guide (Emerald, pkgutils, OpenRC) |

## Status

No package in this tree has been compiled on the machine that wrote it. The
recipes pass `bash -n` and `sh -n`, every source URL and sha256 was checked,
and the generated build order is verified, but nothing was built, no ISO was
booted and Calamares was not run. Treat every command here as a plan.

## Building the book

```sh
cd docs/blfs-pacman
make            # html/book.html and html/index.html
make chunks     # one HTML page per chapter
make wget-list  # collect every source URL from the manifests
```

This needs `python3` and its `markdown` package.
