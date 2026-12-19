# blfs-scripts

BLFS packages, an installer and an ISO builder for a Linux From Scratch system
that uses **pacman** and **SysVinit**.

The base system comes from [`../lfs-scripts`](../lfs-scripts), which follows
<https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/> (LFS with pacman,
SysVinit bootscripts). This tree adds what comes after the base:

* XFCE 4.20 with the complete goodies set, and LightDM
* Firefox, Chromium, LibreOffice, Wine, VirtualBox, Discord and the other
  applications on the list below
* the 32-bit runtime for multilib systems
* Calamares, pre-configured for pacman, LFS, LightDM, XFCE, SysVinit and this
  branding
* a hybrid **BIOS + UEFI** ISO (GRUB and syslinux) with resume support

Every package is a `makepkg` PKGBUILD, built as an unprivileged user, added to
the local `[lfs]` repository with `repo-add` and installed with `pacman -S`
inside the target chroot. Nothing needs systemd.

## Quick start

```sh
# 1. host tools: works on apt, dnf, pacman, zypper, apk, xbps, emerge, ...
sudo ./blfs-scripts/blfs.sh host --install

# 1b. the target directory tree at $LFS (root).  blfs.sh does this on its own
#     when the tree is missing; this is the explicit form
sudo ./blfs-scripts/blfs.sh layout

# 1c. the network the downloads use: Wi-Fi power saving off, then a link check
./blfs-scripts/blfs.sh net

# 2. the LFS base (same stages as lfs-scripts).  For a multilib system:
LFS_MULTILIB=1 sudo -E ./blfs-scripts/blfs.sh base 2

# 2b. kernel support: firmware blobs, then the initramfs
sudo ./blfs-scripts/blfs.sh base kernel
sudo ./blfs-scripts/blfs.sh kernel
sudo ./blfs-scripts/blfs.sh initramfs

# 3. write the PKGBUILDs from the manifests
./blfs-scripts/blfs.sh ports

# 4. the extra packages, group by group
sudo ./blfs-scripts/blfs.sh x11
sudo ./blfs-scripts/blfs.sh desktop
sudo ./blfs-scripts/blfs.sh extras
sudo ./blfs-scripts/blfs.sh installer

# 5. the ISO
sudo ./blfs-scripts/blfs.sh iso iso/stormfs-$(date +%Y%m%d).iso
```

Without arguments, `blfs.sh` opens a menu. It uses `dialog`, then `whiptail`,
and falls back to plain numbered text when neither is installed, so it works
over ssh and in scripts.

## Layout

| Path | Contents |
|---|---|
| `blfs.sh` | the driver: menu, stages, resume, ISO hand-off |
| `lib/common.sh` | logging, step state, chroot helper, downloader |
| `lib/tui.sh` | `dialog` / `whiptail` / plain-text menus and checklists |
| `lib/deps.sh` | host tool checks and install commands for every distribution |
| `lib/ports.sh` | turns a manifest table into PKGBUILDs |
| `../lfs-scripts/layout.sh` | the FHS tree at `$LFS`; `blfs.sh layout` runs it, and so does the first build step when the tree is missing |
| `../scripts/net.sh` | `fetch()` retries, resumes and recovers a dropped link; `blfs.sh net` prints the card, driver and link |
| `manifest/blfs.conf` | build order and groups |
| `manifest/x11.conf` | Xorg, the input stack and GTK3: version, URL, sha256, depends |
| `manifest/xfce.conf` | XFCE core 4.20 and goodies: version, URL, sha256, depends |
| `manifest/lib32.conf` | the 32-bit library set |
| `pkgs/<name>/PKGBUILD` | hand-written recipes for the non-formulaic packages (dbus, fonts, NVIDIA, broadcom-wl, apps) |
| `calamares/` | installer settings, branding, modules, helper scripts |
| `iso/mkiso.sh` | the ISO builder |
| `iso/files/` | boot menus and the live `rc.local` that publishes the squashfs |
| `docs/BLFS-PACMAN.md` | how to do BLFS with pacman and SysVinit |
| `docs/YOUTUBE-NOTES.md` | video script for installing this system |

`work/`, `state/` and `logs/` are generated and are safe to delete.

## Resume and logs

Each step is one line in `state/build.state`:

```
pkg:xfce4-panel=ok
pkg:chromium-bin=fail
```

Re-running the same command skips `ok` steps and repeats `running` and `fail`
steps. Logs are in `logs/pkg/<name>.log`. `./blfs.sh status` prints the table.
`FORCE=1` rebuilds everything.

The ISO builder has its own state under `work/iso/.state`, so an interrupted
ISO build continues from the last finished step (overlay, squashfs, initramfs,
EFI, syslinux, iso).

## Package list

| Package | Version | Kind |
|---|---|---|
| firefox-bin | 162.0 | Mozilla binary |
| chromium-bin | snapshot 1767915 | Chromium snapshot binary |
| libreoffice-bin | 26.8.3 | TDF binary bundle |
| discord | 1.0.173 | vendor `.deb` |
| rustdesk-bin | 1.5.5 | vendor `.deb` |
| virtualbox | 7.2.22 | Oracle `.run` |
| nvidia | 620.85.02 | driver, kernel module built in the target |
| lib32-nvidia-utils | 620.85.02 | 32-bit libraries from the same `.run` |
| wine-staging | 11.23 | Wine + Staging patch set |
| winetricks | 20260125 | script only |
| mintstick | master.mint27 | Linux Mint USB tool |
| gparted | 1.8.0 | partition editor |
| lightdm / lightdm-gtk-greeter | 1.32.0 / 2.0.9 | display manager |
| calamares | 3.3.14 | installer |
| xfce core | 4.20.x | 17 components |
| xfce4-goodies | latest of each | 51 apps, panel plugins, Thunar plugins |

`manifest/xfce.conf` holds the full list with URL and sha256 for every entry.

## Multilib

The base build is 64-bit only by default. For a multilib system:

```sh
LFS_MULTILIB=1 sudo -E ./lfs-scripts/bootstrap.sh 2
```

That asks for gcc with `--enable-multilib --with-multilib-list=m32,m64` (see
`lfs-scripts/pkgs/gcc/PKGBUILD`). The multilib group now also handles a base
that fell back to 64-bit only. Run:

```sh
sudo MULTILIB=1 ./blfs-scripts/blfs.sh multilib
```

The group first builds `lib32-gcc-bootstrap` (a temporary 32-bit libgcc and
start files), then `pkgs/lib32-glibc` (second glibc pass with `CC="gcc -m32"`
into `/usr/lib32`), then `gcc-multilib` (the real multilib `gcc` package, which
replaces the base 64-bit only gcc). `manifest/lib32.conf` adds zlib, libpng, expat, libffi,
pcre2, GLib, FreeType, fontconfig and the X client libraries (`libX11`,
`libxcb`, `libXext`, `libXrender`, `libXfixes`, `libXi`, `libXtst`,
`libXrandr`, `libXcursor`, `libXinerama`, `libXcomposite`, `libXdamage`,
`libXau`, `libXdmcp`) for the same ABI. Every row has the same version as its
64-bit partner, or as the LFS base for zlib, libffi and pcre2. `lib32-glib`
builds with meson and takes `--libdir=lib32`; it needs zlib, libffi and pcre2,
and turns off `libmount` and `selinux` for the 32-bit build. These groups run
after `x11`, and `blfs.sh all` does that order for you. `lib32-nvidia-utils`
and the Wine 32-bit build use them.

If `gcc -m32 -print-libgcc-file-name` does not end in `/32/libgcc.a`, the
`gcc-multilib` step has not installed yet; finish the `multilib` group before
building other 32-bit packages.

## ISO

```sh
sudo ./blfs-scripts/blfs.sh iso iso/stormfs-20261210.iso
```

The script checks host tools, finds a package manager that can install what is
missing and prints the exact command (it never installs anything itself), then:

1. copies the root filesystem into `work/iso/live/rootfs` (the source is not
   touched),
2. compresses it (`boot/rootfs.sfs`, or `LiveOS/squashfs.img` when the system
   has dracut),
3. builds the live initramfs with the same initramfs the system has,
4. makes a GRUB `bootx64.efi` inside an 8 MiB FAT `efiboot.img` for UEFI,
5. copies syslinux 6.03 for legacy BIOS,
6. writes one hybrid image with `xorriso` (`-isohybrid-mbr`,
   `-isohybrid-gpt-basdat`), volume label `STORMFS`.

`iso/files/live-rc.local` is installed in the live system. It finds the boot
medium by volume label and publishes the compressed root filesystem at
`/run/stormfs/rootfs.squashfs`, which is the path the installer unpacks.

## Calamares

`calamares/settings.conf` runs: welcome, locale, keyboard, partition, users,
summary, then partition, mount, unpackfs, machineid, fstab, locale, keyboard,
localecfg, hwclock, users, networkcfg, `shellprocess@pacman`,
displaymanager (LightDM), `shellprocess@sysv-services`, grubcfg, bootloader,
`shellprocess@initramfs`, removeuser, umount, finished.

Three steps are not stock Calamares modules, so they are the stock
`shellprocess` module with an instance id and a shell helper in
`calamares/scripts/`:

* `pacman-target.sh` installs extra packages into the target with
  `pacman --root`, from the list in `calamares/stormfs-packages.conf`
  (empty by default, so it is a no-op),
* `sysv-enable.sh` creates the `/etc/rc.d/rc<level>.d/S<nn><svc>` links for the
  SysV services and sets `id:5:initdefault:` in `/etc/inittab`,
* `initramfs-rebuild.sh` rebuilds the target initramfs, and exits 0 when the
  system has none.

`calamares/install-preset.sh <rootfs>` copies the tree to
`<rootfs>/etc/calamares` and is idempotent.

## Kernel, firmware and initramfs

The kernel is the newest stable release on kernel.org. `KERNEL=7.4.0` is
shortened to `7.4` (kernel.org never names the first release `7.4.0`), and
`KERNEL=7.4-rc6` builds the mainline release candidate. The `kernel` group adds
`linux-firmware` (about 1.5 GiB installed) and `dracut`; `blfs.sh initramfs`
then writes `/boot/initramfs-<kver>.img`, which the bootloader needs for LUKS,
LVM and Btrfs roots. Calamares runs the same step before it writes `grub.cfg`.

## Package versions

`manifest/x11.conf`, `manifest/xfce.conf` and `manifest/lib32.conf` are pinned to
the newest stable release of each package; every URL returned 200 on
2026-12-10 and every sha256 was taken from the downloaded tarball.

The LFS base is different: `lfs-scripts/files/sources.list` keeps the versions
of the LFS book, because the patches in `lfs-scripts/steps/` are written against
them. Changing a version there means checking its patch too.

## Before you start the desktop group

The XFCE packages need Xorg, GTK3, D-Bus and fonts. The `x11` group builds them
from `manifest/x11.conf`, so run `sudo ./blfs.sh x11` before the desktop group.
`./blfs.sh check` prints which pkg-config modules are still missing.

See `docs/BLFS-PACMAN.md` for the order and the commands.

## Other trees and the books

`../apt-scripts` builds the same packages as `.deb` files and installs them with
`apt-get`. It reads the package tables from `manifest/` here, so versions and
hashes never differ between the two trees; only the packaging changes. Its
hand-written recipes are dpkg, apt, dbus and lib32-glibc, and the rest of the
prebuilt recipes are still pacman-only.

The books are in `../docs`:

| Book | Covers |
|---|---|
| `docs/lfs-pacman` | the base system, in the layout of Linux From Scratch (w/Pacman) |
| `docs/blfs-pacman` | this tree, in the same layout: groups, X11, multilib, XFCE, extras, Qt6, SLFS, Calamares, ISO |
| `docs/blfs-book` | this tree: groups, manifests, multilib, XFCE, Qt6, SLFS, Calamares, ISO |
| `docs/apt-book` | the dpkg/apt tree: deb format, repository, multilib, groups |
| `docs/lfs-book` | an older base guide (Emerald, pkgutils, OpenRC) |
| `docs/openrc-book` | OpenRC services on the same base |

Build one with `make -C ../docs/blfs-book` (needs `python3` and `markdown`).

## What is not verified

* No package in this tree has been compiled. The recipes were syntax-checked
  (`bash -n`, `sh -n`) and their sources exist at the pinned URLs with the
  pinned sha256 values, but no build was run.
* No ISO was built or booted: this machine has no `xorriso`, `mksquashfs`,
  `grub-mkimage` or `mtools`.
* Calamares was not run. Its YAML parses and its module names match Calamares
  3.3.14 sources, but the install path is untested.
* The StormFS branding images (`logo.png`, `welcome.png`) were generated for
  this project and are real artwork, but nobody has looked at them inside a
  running installer.
* 32-bit packages need a multilib gcc from the base build; that path is
  untested, including the 22 rows in `manifest/lib32.conf` and `lib32-glib`.
* `../apt-scripts` was never built: dpkg, apt and every generated `.deb` were
  syntax-checked only.
* `linux-firmware` (680 MB download, about 1.5 GiB installed) and `dracut` were
  written from the upstream layout but never built. dracut's `make install` and
  its `configure` script have not run here.
* No initramfs was generated: `blfs.sh initramfs` and the Calamares step are
  untested against a real kernel.
* `broadcom-wl` now ships a 23-file patch set (`pkgs/broadcom-wl/patches/`)
  that stops at Linux 7.2, so it should compile on 7.3.8, but nobody built it:
  no kernel tree and no gcc ran here. A 7.3 API change may still stop it, and
  the log then names the function that needs a new patch. Cards handled by
  `brcmfmac` need only `linux-firmware`.
* The dbus recipe follows the BLFS steps (user, machine-id, SysV script), but
  no boot was run with it.
