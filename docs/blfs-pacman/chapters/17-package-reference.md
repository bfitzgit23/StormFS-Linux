# Chapter 17: Package Reference

## What the tree builds

320 packages in ten groups. 293 of them are generated from the four manifest
tables; 27 are hand-written PKGBUILDs.

| Group | Packages | Source |
|---|---|---|
| kernel | 2 | `pkgs`: linux-firmware, dracut |
| drivers | 2 | `pkgs`: nvidia, broadcom-wl |
| x11 | 66 | 63 rows of `x11.conf` + dbus + 2 font packages |
| multilib | 24 | lib32-glibc + 22 rows of `lib32.conf` + lib32-nvidia-utils |
| desktop | 70 | 68 rows of `xfce.conf` + lightdm + lightdm-gtk-greeter |
| extras | 11 | `pkgs`: the applications of chapter 11 |
| qt6 | 1 | `pkgs`: qtbase |
| slfs | 143 | 3 toolchains + 140 rows of `slfs.conf` |
| installer | 1 | `pkgs`: calamares |

The totals add up: 63 + 68 + 140 + 22 = 293 generated, and 27 hand-written.

```sh
$ ./blfs.sh deps x11 | wc -l
66
$ ./blfs.sh deps desktop | wc -l
70
$ ./blfs.sh deps slfs | wc -l
143
```

## Groups and order

```text
kernel  drivers  x11  multilib  desktop  extras  qt6  slfs  installer
```

The order is the dependency order, not a preference:

* `kernel` and `drivers` before everything that can use firmware or a GPU.
* `x11` after them: the X server and GTK3 are what the desktop and the
  applications link against.
* `multilib` after `x11`: the 32-bit X libraries link the 64-bit ones.
* `desktop`, then `extras`: the applications need the desktop libraries.
* `qt6` before `slfs` (PrismLauncher) and before `installer` (Calamares).
* `installer` last: it is the only package that installs into `/etc/calamares`
  and expects the rest of the system to exist.

`./blfs.sh deps` with no group checks that no package needs one from a later
group:

```sh
$ ./blfs.sh deps
 ok  every dependency is built in this group or an earlier one
```

## The hand-written PKGBUILDs

| Package | Version | Group | Why hand-written |
|---|---|---|---|
| linux-firmware | 20261124 | kernel | blob tree, no build |
| dracut | 113 | kernel | configure options, no systemd units |
| nvidia | 620.85.02 | drivers | vendor `.run`, kernel module in the target |
| broadcom-wl | 6.30.223.271 | drivers | out-of-tree module, build against the running kernel |
| dbus | 1.16.6 | x11 | user, machine-id, SysVinit script |
| ttf-liberation | 2.1.5 | x11 | prebuilt TTFs |
| ttf-dejavu | 2.37 | x11 | prebuilt TTFs |
| lib32-glibc | 2.44 | multilib | second glibc pass into `/usr/lib32` |
| lib32-nvidia-utils | 620.85.02 | multilib | 32-bit libraries from the driver `.run` |
| lightdm | 1.32.0 | desktop | user, `/etc/lightdm`, SysVinit script |
| lightdm-gtk-greeter | 2.0.9 | desktop | configure options, greeter config |
| firefox-bin | 162.0 | extras | Mozilla tarball |
| chromium-bin | r1767915 | extras | snapshot zip, setuid sandbox |
| libreoffice-bin | 26.8.3 | extras | TDF bundle of `.deb` files |
| wine-staging | 11.23 | extras | Wine plus the Staging patch set |
| winetricks | 20260125 | extras | one shell script |
| virtualbox | 7.2.22 | extras | Oracle `.run`, module built on the target |
| gparted | 1.8.0 | extras | configure options |
| mintstick | master.mint27 | extras | Python program, no build |
| discord | 1.0.173 | extras | vendor `.deb` |
| rustdesk-bin | 1.5.5 | extras | vendor `.deb` |
| oh-my-bash | 94c2977 | extras | shell framework |
| qtbase | 6.12.1 | qt6 | Qt configure switches |
| go-bin | 1.27.5 | slfs | prebuilt toolchain |
| jdk-bin | 17.0.21.1 | slfs | prebuilt toolchain |
| rust-bin | 1.100.1 | slfs | prebuilt toolchain |
| calamares | 3.3.14 | installer | cmake options, no bundled config |

`pkgs/` has no other directory. Everything else is a table row.

## Where the versions come from

Two rules, and they do not point at the same place:

* **The manifests** (`x11.conf`, `xfce.conf`, `slfs.conf`, `lib32.conf`) are
  pinned to the newest stable release of each package. Every URL was checked
  and every sha256 was taken from the downloaded tarball on 2026-12-10.
  XFCE core stays on the 4.20 series even where a 4.21 development release
  exists; the goodies follow their own version numbers.
* **The LFS base** (`lfs-scripts/files/sources.list`) keeps the versions the
  LFS book used, because the patches in `lfs-scripts/steps/` are written
  against them. Changing a version there means checking its patch too.

The kernel is separate again: `KERNEL` selects it and the default is 7.3.8,
the newest stable release at the time of writing.

## The other tree

`../apt-scripts` builds the same packages as `.deb` files and installs them
with `apt-get`. It reads the same manifest tables, so a version or a hash never
differs between the two trees; only the packaging changes.

| | `blfs-scripts` (pacman) | `apt-scripts` (dpkg + apt) |
|---|---|---|
| recipe | `PKGBUILD` | `build.sh` + `DEBIAN/control` |
| build | `makepkg` as the `pacman` user | plain `make`/`ninja` as root in the chroot |
| package | `.pkg.tar.zst` | `.deb` |
| repository | `/srv/pacman/repos/lfs` | `/srv/apt/repo` |
| index | `lfs.db.tar.xz` via `repo-add` | `Packages` via `dpkg-scanpackages` |
| install | `pacman -S <name>` | `apt-get install <name>` |
| file owner | `pacman -Qo <path>` | `dpkg -S <path>` |
| groups | 9 | 10 (the same, plus `pm`) |
| recipes | 27 PKGBUILDs + 293 generated | 29 build.sh + 293 generated |
| 32-bit | `lib32-*` in `/usr/lib32` | same names, `Architecture: i386` |

Every recipe that exists here also exists there: the apt tree has one
`build.sh` per PKGBUILD, plus `dpkg` and `apt` themselves. The two extra
recipes are the package manager, which the pacman tree takes from the base.

Both trees install to the same paths, so a package built by one can be
installed on a system built by the other - but do not run both package
managers on one system. They do not know about each other's files.

## What a package installs

```sh
# pacman -Ql qtbase | head
# pacman -Qo /usr/bin/xfce4-panel
# pacman -Qi lightdm
```

The three questions that matter after a build are `-Ql` (what files), `-Qo`
(which package owns a file) and `-Qi` (version, size, install date,
dependencies). The last one is also how you find a package that was installed
but never used.

## The books

| Book | Covers |
|---|---|
| `../lfs-pacman` | the base system this book starts from |
| `../blfs-pacman` | this book |
| `../blfs-book` | the same tree, chapter by chapter, with more detail per group |
| `../apt-book` | the dpkg/apt tree |
| `../lfs-book` | an older base guide (Emerald, pkgutils, OpenRC) |
| `../openrc-book` | OpenRC services on the same base |

> **Not verified:** the counts above are from `manifest/blfs.conf` and the four
> tables, which is what the driver reads. No package in this tree has been
> compiled, so no count of built packages can be given.
