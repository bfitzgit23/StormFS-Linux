# Chapter 1: Introduction

## What this book is

This is the Beyond Linux From Scratch book for a StormFS system whose base was
built with pacman. It starts where
[Linux From Scratch (with Pacman)](../lfs-pacman/README.md) ends: a system that
boots to a login prompt with SysVinit, and whose files are owned by packages.

The base gives you a compiler, the C library, a shell, the core utilities and a
kernel. It does not give you X, a desktop, fonts, a browser or an installer.
This book adds them.

## Why every package becomes a PKGBUILD

The BLFS book says:

```sh
$ ./configure --prefix=/usr
$ make
# make install
```

That works. The result is a program that no package manager knows about:

```sh
# pacman -Q gtk3
error: package 'gtk3' was not found
```

You cannot list it, upgrade it, remove it, or ask which package owns a file. On
a system that already uses pacman for its base this is a step backwards: half
the system is tracked and half is a pile of untracked files.

This book wraps the same build in a PKGBUILD. `makepkg` runs the build as an
unprivileged user, `repo-add` puts the result in a local repository, and
`pacman -S` installs it inside the target chroot. The configure options and the
installed files are the same as in the BLFS book. Only the bookkeeping changes.

The difference is visible at once:

```sh
# pacman -Q gtk3
gtk3 3.24.52-1
# pacman -Qo /usr/lib/libgtk-3.so.0
/usr/lib/libgtk-3.so.0 is owned by gtk3 3.24.52-1
```

## No systemd

Nothing here needs systemd, and no package ships a unit file:

* the base starts with SysVinit and the LFS bootscripts;
* services live in `/etc/rc.d/init.d/` and are enabled by links in
  `/etc/rc.d/rc<level>.d/`;
* the dbus recipe writes its own `/etc/rc.d/init.d/dbus`, and its install
  script creates the start and stop links.

A package whose upstream only ships a unit file gets a small SysV script in its
PKGBUILD, or the file is dropped from the package. If you see `systemctl` in a
recipe, it is a bug.

## What is in scope

| Part | Adds |
|---|---|
| kernel support | `linux-firmware`, `dracut` and the initramfs |
| drivers | the NVIDIA driver and the Broadcom Wi-Fi driver |
| X11 | Xorg, the input stack, the GTK3 chain |
| multilib | the 32-bit runtime and its X libraries |
| desktop | XFCE 4.20 with the goodies, LightDM and its greeter |
| extras | Firefox, Chromium, LibreOffice, Wine, VirtualBox, gParted and friends |
| Qt6 | the `qtbase` module: Core, Gui, Widgets, Network |
| SLFS | the Supplemental LFS set and the Go, JDK and Rust toolchains |
| installer | Calamares, configured for this system |
| image | a hybrid BIOS + UEFI live ISO |

## What is not in scope

* **A package for every BLFS page.** The four manifest tables cover 293
  tarballs, and `pkgs/` has 27 hand-written recipes. Anything else you build
  from the BLFS book stays outside pacman until you write a recipe for it.
* **Upgrades from a remote mirror.** The repository is local:
  `/srv/pacman/repos/lfs`, served by `file://` through `/etc/pacman.conf`. There
  is no signing key and no server.
* **A second init system.** OpenRC and systemd are not supported here. The
  `../openrc-book` describes OpenRC on an older base.
* **Mesa and OpenGL.** This system has no Mesa and no libglvnd. Qt6 is built
  with `-no-opengl`, and nothing on the ISO renders with GL.

## The three trees

| Tree | Builds | Book |
|---|---|---|
| `../lfs-scripts` | the base: toolchain, chapter 8 packages, SysVinit, kernel | `../lfs-pacman` |
| `../blfs-scripts` | this book: X11, desktop, extras, Qt6, SLFS, installer, ISO | this one |
| `../apt-scripts` | the same packages as `.deb` files, installed with apt | `../apt-book` |

The two packaging trees read the same manifest tables, so a version or a
sha256 never differs between a pacman package and a deb package. Only the
recipe format and the install step change.

## Versions

The base is built from the current LFS development book, not from the March
2025 copy of the pacman book: glibc 2.44, gcc 16.2.0, kernel 7.3.8. The
packages in this book are pinned to the newest stable release of each project
on the day the tables were written, and every table row carries the sha256 of
the tarball it names.

## Status: a plan, not a report

No package in this tree has been compiled on the machine that wrote it. The
recipes pass `bash -n`, the driver scripts pass `sh -n`, every source URL
returned 200 and every sha256 was taken from the downloaded file, and the
generated build order is checked against the dependency columns. Nothing was
built, no ISO was booted, and Calamares was never run.

Read every chapter as a plan that has been checked on paper. The first real
build will find the errors that a syntax check cannot.

## Where to go next

* [How to Build BLFS with pacman](02-how-to-build.md) - the commands, in order.
* [Preparing the Host and the Target](03-preparing-host.md) - what must exist
  before the first package builds.
* [Manifests and Generated Ports](04-manifests-and-ports.md) - how one table
  row becomes a PKGBUILD.
