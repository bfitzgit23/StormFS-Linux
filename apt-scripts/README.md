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

# 1b. the partition, if the target does not exist yet.  This ERASES the disk
#     (GPT: 512 MiB EFI plus ext4 root); --dry-run first
sudo ./lfs-scripts/bootstrap.sh disk /dev/sdX

# 1c. the target directory tree at $LFS (root).  apt.sh does this on its own
#     when the tree is missing; this is the explicit form
sudo ./apt-scripts/apt.sh layout

# 1d. the network the downloads use: Wi-Fi power saving off, then a link check
./apt-scripts/apt.sh net

# 2. the LFS base (pacman, as the LFS book builds it).  For multilib:
LFS_MULTILIB=1 sudo -E ./apt-scripts/apt.sh base 2

# 3. write the deb ports from the manifests
./apt-scripts/apt.sh ports

# 4. the package manager, then the packages
sudo ./apt-scripts/apt.sh pm
sudo ./apt-scripts/apt.sh kernel
sudo ./apt-scripts/apt.sh drivers
sudo ./apt-scripts/apt.sh x11
sudo ./apt-scripts/apt.sh desktop
sudo ./apt-scripts/apt.sh extras
sudo ./apt-scripts/apt.sh qt6
sudo ./apt-scripts/apt.sh slfs
sudo ./apt-scripts/apt.sh installer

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
| `lib/deps.sh` | host tools for this tree; the package names live in `../scripts/host-deps.sh` |
| `lib/ports.sh` | turns a manifest row into `work/ports/<name>/build.sh` |
| `lib/deb.sh` | the in-target helper: fetch, build, `dpkg-deb`, index, `apt-get` |
| `../lfs-scripts/layout.sh` | the FHS tree at `$LFS`; `apt.sh layout` runs it, and so does the first build step when the tree is missing |
| `../scripts/net.sh` | `fetch()` retries, resumes and recovers a dropped link; `apt.sh net` prints the card, driver and link |
| `manifest/blfs.conf` | group order for this tree |
| `pkgs/<name>/build.sh` | the 30 hand-written recipes (dpkg, apt, dbus, the fonts, the drivers, the extras, qtbase, calamares, ...) |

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
| `kernel` | `linux-firmware` 20261124, `dracut` 113 |
| `drivers` | `nvidia` 620.85.02, `broadcom-wl` 6.30.223.271 |
| `x11` | `manifest/x11.conf`: Xorg, the input stack, GTK3; plus dbus and the two font families |
| `multilib` | `lib32-glibc`, `manifest/lib32.conf`, `lib32-nvidia-utils` |
| `desktop` | `manifest/xfce.conf`: XFCE 4.20 core and goodies; plus LightDM and its greeter |
| `extras` | Firefox, Chromium, LibreOffice, Wine, VirtualBox, gparted, mintstick, Discord, RustDesk, oh-my-bash, winetricks |
| `qt6` | `qtbase`: Qt6 Core, Gui, Widgets and Network |
| `slfs` | `go-bin`, `jdk-bin`, `rust-bin`, then `manifest/slfs.conf` |
| `installer` | Calamares, then `blfs-scripts/calamares/install-preset.sh` |

`./apt.sh deps` checks that no group needs a package a later group builds.
`./apt.sh deps <group>` prints the build order of one group.

## Every recipe is converted

Every package the pacman tree has in `../blfs-scripts/pkgs` now has a
`build.sh` here too, so no package is pacman-only. Some of those recipes need
libraries that no table in either tree lists: they build only after you install
those by hand from the BLFS book.

| Recipe | Builds only after you install |
|---|---|
| `lightdm` | Linux-PAM, libgcrypt, polkit, libxklavier, libXaw |
| `calamares` | KDE Frameworks, yaml-cpp, kpmcore, boost, parted, polkit-qt |
| `gparted` | gtkmm3, glibmm, atkmm, pangomm, cairomm, libsigc++, parted, udisks2, polkit, librsvg |
| `firefox-bin`, `chromium-bin` | NSS and NSPR (BLFS ch. 17) |
| `virtualbox` | libcap, procps |
| `rustdesk-bin` | libva, gstreamer, libpulse, alsa-lib, xdotool |
| `winetricks` | cabextract, unzip |

The `depends` field of a recipe names only packages this tree packs. A base
package (`glibc`, `gcc`, `zlib`, `openssl`, `sqlite`, `python`, `kmod`) is a
comment, not a `Depends` line: apt has no `.deb` for it, so a `Depends` on it
would stop the install.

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
* The `postinst` and `postrm` scripts of every hand-written recipe were written
  from the pacman recipes; no install was run.
* No hand-written recipe was compiled or unpacked. Each runs the same
  configure, cmake or extraction steps as its PKGBUILD, and each `depends`
  field names only packages this tree packs, so a `Depends:` line never names a
  package apt cannot find.
* `linux-firmware` packs about 1.5 GB, and `libreoffice-bin`, `firefox-bin`
  and `chromium-bin` pack several hundred MB each. Keep space in
  `/srv/apt/repo`.
* The vendor recipes (`firefox-bin`, `chromium-bin`, `libreoffice-bin`,
  `discord`, `rustdesk-bin`, `virtualbox`, `nvidia`, `jdk-bin`, `go-bin`,
  `rust-bin`) assume the upstream file layout the PKGBUILD describes. A changed
  release may move a directory; the recipe stops with a message instead of
  packing an empty package.
