# StormFS Linux From Scratch (with Pacman)

The Linux From Scratch book for StormFS, written the way
[Linux From Scratch (w/Pacman)](https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/)
writes it: every package of chapter 8 is a PKGBUILD, pacman installs it from a
local repository, and the system boots with SysVinit and the LFS bootscripts.

> **Book:** Linux From Scratch, SysVinit edition, with pacman
> **Base:** glibc 2.44, gcc 16.2.0, binutils 2.47, kernel 7.3.8
> **Package manager:** pacman 7.0.0, packages built by `makepkg` as the
> `pacman` user and added with `repo-add`
> **Init system:** SysVinit with the LFS bootscripts
> **Driver:** `../lfs-scripts/bootstrap.sh`

## Table of Contents

### Part I. Introduction

1. [Introduction](chapters/01-introduction.md)
2. [How to Build an LFS System](chapters/02-how-to-build.md)

### Part II. Preparing for the Build

3. [Preparing the Host System](chapters/03-preparing-the-host.md)
4. [Packages and Patches](chapters/04-packages-and-patches.md)
5. [Final Preparations](chapters/05-final-preparations.md)

### Part III. Building the Cross Toolchain and Temporary Tools

6. [Compiling a Cross-Toolchain](chapters/06-cross-toolchain.md)
7. [Cross Compiling Temporary Tools](chapters/07-temporary-tools.md)
8. [Entering the Chroot and Building More Temporary Tools](chapters/08-entering-chroot.md)

### Part IV. Building the LFS System

9. [Package Management with pacman](chapters/09-package-management.md)
10. [Installing Basic System Software](chapters/10-basic-system-software.md)
11. [Basic System Configuration](chapters/11-system-configuration.md)
12. [Making the System Bootable](chapters/12-making-it-bootable.md)
13. [A 32-bit Runtime: Multilib](chapters/13-multilib.md)
14. [Archiving the Base and Building the ISO](chapters/14-archive-and-iso.md)

### Part V. Reference

15. [Book Bugs That This Tree Repairs](chapters/15-book-bugs.md)
16. [Troubleshooting](chapters/16-troubleshooting.md)
17. [Package Reference](chapters/17-package-reference.md)

### Appendix

18. [Step Notes for Every Script](chapters/18-step-notes.md)

## About This Book

The stock LFS book ends chapter 8 with a system whose files no package manager
knows about. This book keeps the same commands but wraps each package in a
PKGBUILD, so `pacman -Q` lists it, `pacman -R` removes it and `pacman -Qo` says
which package owns a file.

Two other things differ from the stock book:

* **SysVinit, not systemd.** `sysvinit` supplies `/sbin/init`, and the
  `lfs-bootscripts` package supplies `/etc/rc.d/init.d/*` and `/etc/rc.d/rc*.d/`.
  There is no `/etc/sv`, no `runsvdir` and no unit file anywhere.
* **The versions come from the current LFS development book**, not from the
  March 2025 copy of the pacman book. The recipes are the book's PKGBUILDs with
  the version, URL and checksum values replaced.

## Companion Books

| Book | Covers |
|---|---|
| `../lfs-book` | the older base guide; it describes Emerald, pkgutils and OpenRC |
| `../blfs-pacman` | what comes after this base, in the same style |
| `../blfs-book` | the BLFS tree as it was first written |
| `../apt-book` | the same packages built as `.deb` files with dpkg and apt |

## Status

No stage of this book has been built end to end. The recipes pass `bash -n`,
the step scripts pass `sh -n`, and every source URL and checksum in
`files/sources.list` was checked, but a full build needs root, a spare
partition and hours of time. Treat every command here as a plan until it runs.

## Building the book

```sh
cd docs/lfs-pacman
make            # html/book.html and html/index.html
make chunks     # one HTML page per chapter
make wget-list  # collect every source URL
```

This needs `python3` and its `markdown` package.
