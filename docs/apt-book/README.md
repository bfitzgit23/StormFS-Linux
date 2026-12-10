# StormFS Linux DPKG + APT Book

How to add the desktop, the applications and the 32-bit runtime to a Linux From
Scratch base that uses **dpkg** and **apt** as its package manager, with
**SysVinit**.

> **Base:** LFS 13.1 style system built by `../lfs-scripts` — glibc 2.44,
> gcc 16.2.0, kernel 7.3.8
> **Package manager:** dpkg 1.23.12, apt 3.3.9
> **Package format:** `.deb`, built with `dpkg-deb`, installed with `apt-get`
> **Init system:** SysVinit bootscripts
> **Driver:** `../apt-scripts/apt.sh`

## Table of Contents

1. [Introduction](chapters/01-introduction.md)
2. [The Debian Package Format](chapters/02-deb-package-format.md)
3. [Bootstrapping dpkg and apt](chapters/03-bootstrapping-dpkg-and-apt.md)
4. [The apt-scripts Tree](chapters/04-apt-scripts-tree.md)
5. [Generating Deb Ports](chapters/05-generating-deb-ports.md)
6. [The Local Repository and sources.list](chapters/06-repository-and-sources.md)
7. [Multilib with dpkg](chapters/07-multilib.md)
8. [Groups and Build Order](chapters/08-build-order.md)
9. [The X11, Desktop, Extras, Qt6 and SLFS Groups](chapters/09-desktop-groups.md)
10. [The Live ISO](chapters/10-live-iso.md)
11. [pacman and apt Side by Side](chapters/11-pacman-vs-apt.md)
12. [Troubleshooting](chapters/12-troubleshooting.md)

## About This Book

StormFS has two packaging layers over one base system. The first,
`../blfs-scripts`, builds every package as a PKGBUILD and installs it with
pacman; [the BLFS book](../blfs-book/README.md) covers it. The second,
`../apt-scripts`, builds the same packages as `.deb` files and installs them
with `apt-get`. This book covers the second one.

The two trees share the package tables in `../blfs-scripts/manifest`. One row
describes one tarball — its version, URL, sha256, dependencies and configure
options — and both packagers build it. What differs is the packaging: the recipe
format, the package file, the repository index and the install command.

That design has one rule: **do not edit a version in one tree only**. Change
the shared table, then regenerate both.

## Conventions

- Commands that need root are prefixed with `#`
- Commands that do not are prefixed with `$`
- Commands run from the `apt-scripts` directory unless a path says otherwise
- Package versions are noted where they matter

## Prerequisites

- A finished LFS base at `/mnt/lfs`, with its kernel and bootloader
- The host tools from `./apt.sh host --install`, including `dpkg-dev` and
  `fakeroot`
- Network access for the source tarballs
- Root for the build groups: they install packages inside a chroot

## Status

No package in this tree has been compiled on the machine that wrote it. The
port generation, the dependency check and the shell syntax were verified; the
builds, the `postinst` scripts and the repository flow were not run. Every
command here is a plan until it runs on a real target.

## Building the book

```sh
cd docs/apt-book
make              # html/book.html and html/index.html
make chunks       # one HTML page per chapter
make wget-list    # collect every source URL from the tables and recipes
```

This needs `python3` and its `markdown` package.
