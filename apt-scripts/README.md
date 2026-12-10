# apt-scripts

BLFS packages for a Linux From Scratch system that uses **dpkg** and **apt** as
its package manager, with **SysVinit**.

This is the second packaging layer of the tree. `../blfs-scripts` builds the
same packages as PKGBUILDs and installs them with pacman. This tree builds them
as `.deb` files with `dpkg-deb` and installs them with `apt-get`. The package
tables in `../blfs-scripts/manifest` are **shared**, so a version or a sha256
never differs between the two trees: one row describes one tarball, and both
packagers build it. Only the packaging changes.

The base system, its kernel and its bootloader come from `../lfs-scripts`, as
the LFS book describes. This tree starts at the first BLFS package.

## Quick start

```sh
# 1. host tools: gcc, dpkg-dev, fakeroot, xorriso, ...
sudo ./apt-scripts/apt.sh host --install

# 2. the LFS base (pacman, as the LFS book builds it).  For multilib:
LFS_MULTILIB=1 sudo -E ./apt-scripts/apt.sh base 2

# 3. write the deb ports from the manifests
./apt-scripts/apt.sh ports

# 4. the package manager, then the packages
sudo ./apt-scripts/apt.sh pm
sudo ./apt-scripts/apt.sh x11
sudo ./apt-scripts/apt.sh desktop
sudo ./apt-scripts/apt.sh slfs

# 5. the ISO
sudo ./apt-scripts/apt.sh iso iso/stormfs-apt-$(date +%Y%m%d).iso
```

Without arguments, `apt.sh` opens a menu (`dialog`, `whiptail`, or plain text).

## Layout

| Path | Contents |
|---|---|
| `apt.sh` | the driver: menu, groups, resume, ISO hand-off |
| `lib/common.sh` | logging, step state, chroot helper, downloader |
| `lib/tui.sh` | `dialog` / `whiptail` / plain-text menus |
| `lib/deps.sh` | host tools, including `dpkg-dev` and `fakeroot` |
| `lib/ports.sh` | turns a manifest row into `work/ports/<name>/build.sh` |
| `lib/deb.sh` | the in-target helper: fetch, build, `dpkg-deb`, index, `apt-get` |
| `manifest/blfs.conf` | group order for this tree |
| `pkgs/<name>/build.sh` | hand-written recipes (dpkg, apt, dbus, lib32-glibc) |

The tables `x11.conf`, `xfce.conf`, `slfs.conf` and `lib32.conf` are read from
`../blfs-scripts/manifest`. A file with the same name in `manifest/` here
overrides one of them for this tree only.

## How one package is built

`./apt.sh ports` writes `work/ports/<name>/build.sh`. At build time the driver
copies it into the target at `/sources/apt-ports/<name>/` and runs it in the
chroot. The script declares the metadata from the manifest row, then sources
`/sources/apt-build/deb.sh`, which:

1. downloads the tarball into `/sources/apt-cache` and checks the sha256,
2. unpacks it into `/sources/apt-work/src`,
3. applies the patches the manifest lists (`url,sha256` pairs, `patch -Np1`),
4. builds with meson, cmake, cargo or `./configure`, whichever the tree ships,
5. installs into `/sources/apt-work/pkg` (`DESTDIR`),
6. writes `DEBIAN/control` (Package, Version, Architecture, Depends, ...),
7. packs `/<repo>/<name>_<version>-1_<arch>.deb` with `dpkg-deb`,
8. regenerates `Packages` and `Packages.gz` with `dpkg-scanpackages`,
9. installs the package with `apt-get install -y <name>`.

`/srv/apt/repo` inside the target is the repository. Its `sources.list.d`
entry is `deb [trusted=yes] file:///srv/apt/repo ./`, so the tree needs no GPG
key; add one before you publish the repository to other machines.

## Groups

| Group | Builds |
|---|---|
| `pm` | dpkg 1.23.12, apt 3.3.9 |
| `x11` | `manifest/x11.conf`: Xorg, the input stack, GTK3; plus dbus |
| `multilib` | `lib32-glibc`, then `manifest/lib32.conf` |
| `desktop` | `manifest/xfce.conf`: XFCE 4.20 core and goodies |
| `slfs` | `manifest/slfs.conf`: the Supplemental LFS set |

`./apt.sh deps` checks that no group needs a package a later group builds.
`./apt.sh deps <group>` prints the build order of one group.

## Not converted yet

These recipes are prebuilt binaries or vendor bundles, and exist only as
PKGBUILDs in `../blfs-scripts/pkgs`:

linux-firmware, dracut, nvidia, lib32-nvidia-utils, broadcom-wl,
ttf-liberation, ttf-dejavu, lightdm, lightdm-gtk-greeter, firefox-bin,
chromium-bin, libreoffice-bin, wine-staging, winetricks, virtualbox, gparted,
mintstick, discord, rustdesk-bin, oh-my-bash, qtbase, go-bin, jdk-bin,
rust-bin, calamares.

Write `pkgs/<name>/build.sh` for one of them the same way `pkgs/dbus/build.sh`
is written, add a line to `manifest/blfs.conf`, and it joins its group. Until
then, the `slfs` group has its Rust packages but not the `rust-bin` toolchain,
and the ISO has no kernel firmware or initramfs of its own: build those from
`../blfs-scripts` or by hand.

## Differences from the pacman tree

| | `blfs-scripts` (pacman) | `apt-scripts` (dpkg + apt) |
|---|---|---|
| recipe | `PKGBUILD` | `build.sh` + `DEBIAN/control` |
| build tool | `makepkg` | plain `make`/`ninja` in the chroot |
| package file | `.pkg.tar.zst` | `.deb` |
| local repo | `repo-add`, `/srv/pacman/repos/lfs` | `dpkg-scanpackages`, `/srv/apt/repo` |
| install | `pacman -S` | `apt-get install` |
| remove | `pacman -R` | `apt-get remove` |
| file owner | `pacman -Qo` | `dpkg -S` |
| 32-bit package | `lib32-*` with `/usr/lib32` | same names, `Architecture: i386` |

Both trees use the same paths for 32-bit libraries (`/usr/lib32`), so a system
built by one tree can install packages from the other.

## What is not verified

* Nothing in this tree was compiled. This machine has no LFS target, no root
  and no gcc, so `dpkg`, `apt` and every generated port were syntax-checked
  only. `build.sh` generation and the dependency check do run.
* apt is built with `-DWITH_GNUTLS=OFF`, so `apt-get` works only with the local
  `file:` repository. Build GnuTLS and turn the flag on for an https mirror.
* dpkg's configure switches (`--disable-start-stop-daemon`, `--without-selinux`)
  follow the upstream options but were not run against 1.23.12.
* The `postinst` scripts for dbus and lib32-glibc were written from the pacman
  recipes; no install was run.
