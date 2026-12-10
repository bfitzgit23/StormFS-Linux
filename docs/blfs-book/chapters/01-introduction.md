# Chapter 1: Introduction

## What BLFS adds

Linux From Scratch gives you a working system: a shell, a compiler, coreutils,
a kernel and a bootloader. It has no graphical stack, no browser, no office
suite and no installer. Beyond Linux From Scratch (BLFS) is the book that adds
them, package by package, with the configure line and the install step for each
one.

This tree follows that book and adds one thing the book does not: every package
is recorded by a package manager. You can list it, remove it, see which files it
owns, and reinstall it after a mistake.

## The three trees

```text
StormFS-Linux/
├── lfs-scripts/     the base system, the kernel and the bootloader
├── blfs-scripts/    everything after the base: this book
├── apt-scripts/     the same packages, built with dpkg and apt
└── docs/            the books, including this one
```

`lfs-scripts/bootstrap.sh` builds the base from the LFS book (the pacman
edition, with SysVinit bootscripts). `blfs-scripts/blfs.sh` starts where that
ends. `apt-scripts/apt.sh` covers the same ground with a different package
manager; [the companion book](../../apt-book/README.md) describes it, and
[Chapter 15](15-package-reference.md) lists what differs.

## pacman, not the book's `make install`

The BLFS book installs each package with `make install`. That is fine on a
throwaway test system. On a system you keep, it has three problems:

1. You cannot remove the package: nothing knows which files it wrote.
2. You cannot upgrade it: the next version overwrites the old files, and files
   the new version dropped stay behind.
3. You cannot tell an orphan file from a package file when two packages fight
   over one path.

A package manager fixes all three. This tree uses pacman, the Arch package
manager, because it is small, has no systemd requirement and builds packages
without a daemon.

| | Book procedure | This tree |
|---|---|---|
| build | `./configure && make` | `makepkg` from a PKGBUILD |
| package file | none | `.pkg.tar.zst` |
| install | `make install` | `pacman -S <name>` |
| remove | `rm` the files | `pacman -R <name>` |
| list files | `find` | `pacman -Ql <name>` |
| file owner | guess | `pacman -Qo /usr/bin/foo` |

The build itself is the same. A PKGBUILD runs the same `configure` line, the
same `make`, and the same `make DESTDIR=... install`; it only adds the metadata
pacman needs.

## SysVinit, not systemd

Nothing in this tree needs systemd. That decision has consequences you meet in
several chapters:

* D-Bus is configured with `--disable-systemd` and ships a SysVinit script
  ([Chapter 5](05-x11-and-gtk3.md)).
* Qt6 is configured with `-dbus-linked` and no systemd integration
  ([Chapter 9](09-qt6.md)).
* LightDM starts from `/etc/rc.d/init.d`, not from a unit file
  ([Chapter 7](07-xfce-and-lightdm.md)).
* The Calamares preset enables services by creating `rc<level>.d` links
  ([Chapter 11](11-calamares.md)).

A package whose upstream has dropped non-systemd support cannot be built here
without a patch. The build fails at configure with a clear message; it does not
silently install a half-working program.

## Order of work

The chapters follow the build order, because each group needs the one before
it:

```text
kernel -> drivers -> x11 -> multilib -> desktop -> extras -> qt6 -> slfs -> installer -> iso
```

`blfs.sh all` runs exactly that sequence. You can also run one group at a time,
which is what you do while learning the tree: a failed group is easier to read
than a failed `all`.

## What you need

* A finished LFS base at `/mnt/lfs`. Check with `ls /mnt/lfs/usr/bin/sh`.
* Root for the build groups: they run inside a chroot, where they install
  packages.
* The host tools `./blfs.sh host --install` reports. They are `gcc`, `make`,
  `pkgconf`, the autotools, `cmake`, `meson`, `ninja`, `xorriso`, `mtools` and
  a few others. The script knows the package name for each on apt, dnf, pacman,
  zypper, apk, xbps, emerge and brew.
* Network access. Every tarball is downloaded from the URL in the manifest, and
  cargo fetches crates during the SLFS builds.

## Status of this book

The tree was written and checked, not built end to end. URLs answered, sha256
values were computed from the downloaded files, the generated recipes parse, and
the dependency check passes. No package was compiled on the machine that wrote
this book. Read every command as a plan, and expect to fix at least one
configure line on a real target.

Chapter 14 collects the errors you are most likely to meet.
