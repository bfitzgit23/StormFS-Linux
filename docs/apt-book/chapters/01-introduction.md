# Chapter 1: Introduction

## Two package managers, one base

StormFS has a base system built by `../lfs-scripts`, and two ways to add
everything after it:

| Tree | Packager | Package file | Install command |
|---|---|---|---|
| `blfs-scripts` | pacman | `.pkg.tar.zst` | `pacman -S` |
| `apt-scripts` | dpkg + apt | `.deb` | `apt-get install` |

Both build the same programs, from the same tarballs, with the same configure
lines. This book covers the second one.

## Why a second layer exists

pacman and apt solve the same problem in different ways, and the difference
shows at the edges:

* **File ownership.** Both record it. `pacman -Qo` and `dpkg -S` answer the same
  question, and both refuse when a second package ships a path another one owns.
* **Repository format.** pacman reads a single `lfs.db.tar.xz`; apt reads a
  `Packages` index. Both are generated from the packages in the repository.
* **Upgrades.** pacman replaces a package wholesale. dpkg has conffile prompts,
  `--force-confold` and `dpkg --configure -a`. A half-finished dpkg install
  leaves the package in a state you must repair.
* **32-bit packages.** pacman needs a distinct name (`lib32-glib`). Debian
  normally uses multiarch (`libglib2.0-0:i386`).

The last two are why this tree is not a copy of the first with a different
`package()` function. The apt layer writes its own recipe format and its own
repository.

## The rule that keeps them in step

The package tables in `../blfs-scripts/manifest` are shared. One row describes
one tarball:

```text
name|version|source-url|sha256|depends|description|configure-options|build-env|patches
```

`../apt-scripts/lib/ports.sh` reads that row and writes a `build.sh`; the pacman
tree reads the same row and writes a `PKGBUILD`. A version bump happens once.

`manifest/blfs.conf` in `apt-scripts` is **not** shared: the groups differ,
because the apt tree starts with dpkg and apt and stops before the recipes that
are only PKGBUILDs (see [Chapter 11](11-pacman-vs-apt.md)).

## What the apt tree builds

| Group | Contents |
|---|---|
| `pm` | dpkg 1.23.12, apt 3.3.9 |
| `x11` | `x11.conf` (63 packages) and dbus |
| `multilib` | `lib32-glibc` and `lib32.conf` (22 packages) |
| `desktop` | `xfce.conf` (68 packages) |
| `slfs` | `slfs.conf` (140 packages) |

That is 293 generated packages and four hand-written ones. The recipes that
remain pacman-only are prebuilt binaries and vendor bundles; they are listed in
[Chapter 4](04-apt-scripts-tree.md).

## Order of work

```text
base (lfs-scripts) -> pm -> x11 -> multilib -> desktop -> slfs -> iso
```

Each group needs the one before it. `./apt.sh all` runs the whole sequence.

## What you need

* A finished LFS base at `/mnt/lfs`, including its kernel and bootloader. The
  base build is the LFS book's job; this tree starts after it.
* Root for the groups, because they install packages inside a chroot.
* The host tools `./apt.sh host` reports, including `dpkg-dev` and `fakeroot`.
* Network access for the tarballs.

## Status

The tree was written and checked, not built. Port generation, dependency
sorting and shell syntax were verified on the machine that wrote it. dpkg, apt
and every generated `.deb` are untested. [Chapter 12](12-troubleshooting.md)
collects what to check first when a build fails.
