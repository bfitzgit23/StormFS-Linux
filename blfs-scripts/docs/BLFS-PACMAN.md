# BLFS with pacman and SysVinit

How to add BLFS packages to a Linux From Scratch system that uses **pacman** as
the package manager and **SysVinit** as the init system.

Assumes the base was built with `../lfs-scripts`, following the book:
<https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/>.
Base versions: **glibc 2.44**, **gcc 16.2.0**, **kernel 7.3.8**.

> **Status:** nothing here was built end to end. Recipes, manifests and URLs were
> checked; no package was compiled. Read each command as a plan. Open points are
> in section 11.

---

## 1. Two ways to install a BLFS package

The BLFS book does `./configure && make && make install`. It works, and it
leaves the package outside the package manager: you cannot list it, remove it,
or see which files it owns.

This tree wraps the same build in a **PKGBUILD**. The result is a
`.pkg.tar.zst` file that pacman installs, upgrades and removes. Flags,
configure options and installed files are the same; only the bookkeeping
changes.

| | Book procedure | This tree |
|---|---|---|
| build | `configure && make` | `makepkg` |
| install | `make install` | `pacman -S <name>` |
| remove | manual `rm` | `pacman -R <name>` |
| list files | `find` | `pacman -Ql <name>` |
| file owner | guess | `pacman -Qo /usr/bin/foo` |

Use the book procedure to debug a build. Use the PKGBUILD when the package must
stay on the system.

---

## 2. Build order

Each step needs the one above it.

```text
1. LFS base            lfs-scripts/bootstrap.sh        chapters 5-9
2. Kernel + bootloader lfs-scripts/bootstrap.sh kernel
3. Firmware + dracut   blfs.sh kernel                  linux-firmware, dracut
4. Initramfs           blfs.sh initramfs               /boot/initramfs-<kver>.img
5. NVIDIA driver       blfs.sh drivers                 optional
6. Xorg + GTK3         blfs.sh x11
7. 32-bit runtime      blfs.sh multilib                optional, after x11
8. XFCE + LightDM      blfs.sh desktop
9. Applications        blfs.sh extras
10. Qt6 base           blfs.sh qt6
11. Supplemental LFS   blfs.sh slfs
12. Calamares          blfs.sh installer
13. ISO                blfs.sh iso
```

The kernel is the newest stable release from kernel.org (`KERNEL=7.3.8` at the
time of writing). `KERNEL=7.4.0` is accepted and shortened to `7.4`, the name
kernel.org uses for the first release of a series, and `KERNEL=7.4-rc6` builds
the current mainline snapshot. `linux-firmware` gives the kernel its Wi-Fi,
Bluetooth, GPU and audio blobs; `dracut` writes the initramfs the bootloader
loads, needed for LUKS, LVM and Btrfs root filesystems.

### dbus and fonts

`dbus` is a hand-written recipe, not a generated one. The tarball alone leaves
the system bus unable to start: there is no `messagebus` user, no machine-id,
and no boot script. `pkgs/dbus` adds all three: `dbus.install` creates the user
and `/etc/machine-id`, and the package ships `/etc/rc.d/init.d/dbus` with
`S22dbus` links in runlevels 2, 3, 4 and 5.

`fontconfig` has no fonts of its own. The `x11` group also installs
`ttf-liberation` (Arial, Times and Courier metrics) and `ttf-dejavu` (the
family GTK and XFCE pick by default). Without them every label in a GTK window
is an empty box.

### Qt6 base

`pkgs/qtbase` is hand-written, not generated: Qt's own `configure` script takes
the feature switches, and the generated template only knows cmake. The recipe
builds the qtbase submodule (Core, Gui, Widgets, Network), not the 424 MB
qt-everywhere tree.

Two features are set explicitly so configure does not decide them by
accident:

- **OpenGL is off** (`-no-opengl`). This system has no Mesa and no libglvnd,
  and nothing here renders with GL. Adding Mesa means Mesa, libglvnd and, for
  the X11 path, more X libraries; that is a separate job.
- **OpenSSL is linked** (`-openssl-linked`). The LFS base builds openssl, so
  QtNetwork gets HTTPS. If openssl were missing, configure now stops with an
error instead of quietly building a Qt without TLS.

`-system-sqlite` and `-dbus-linked` work the same way: both libraries come
from the base system and the x11 group, and Qt uses them instead of a bundled
copy or a silent fallback. To get Qt with OpenGL later, add Mesa and libglvnd
and drop `-no-opengl`.

### Supplemental Linux From Scratch

Step 10 builds the Supplemental LFS book
(https://www.linuxfromscratch.org/slfs/view/dev-sysv/). SLFS lists packages the
other books leave out: servers, graphics tools, window managers, emulators,
games and the SVR4 tooling. `manifest/slfs.conf` has one line per package in
book order, with the book's configure flags and its patches.

The book publishes no checksums, so every `sha256` in that manifest was
computed here from the downloaded upstream file. Patches are listed in the
ninth field as `url,sha256` pairs; `lib/ports.sh` writes them into `source=()`
and applies each one with `patch -Np1` in `prepare()`.

The `depends` column comes from each page's **Required** block, not from the
whole dependency list. A package the page only calls Recommended or Optional
is not a dependency: `flatpak` no longer pulls `libXau`, `foot` no longer
pulls `fcft` (it fetches its own copy), and `limine` no longer pulls `mtools`.
Only names this build produces are kept, so a required BLFS package the build
does not have (ICU, Mesa, FFmpeg) is left out of the row; pacman checks it at
install time.

Three toolchains come first in the group. Each is a prebuilt image, because
the compilers cannot bootstrap themselves from source alone:

| Recipe | Installs | Used by |
|---|---|---|
| `pkgs/go-bin` | Go 1.27.5 in `/usr/lib/go` | the Go page |
| `pkgs/jdk-bin` | Temurin JDK 17 in `/opt/openjdk-17-bin`, link `/opt/jdk` | Java, PrismLauncher |
| `pkgs/rust-bin` | Rust 1.100.1 in `/usr` | eza, fd, ripgrep, helix, typst, jaq, tealdeer, alacritty, fish |

The Rust packages build with `cargo build` and `cargo install`; cargo fetches
the crates at build time, so the build host needs network access. fish builds
with cmake and calls cargo from its build.

`manifest/slfs.conf.unsupported` lists the book pages that are not in the
group, with the reason. Most need a git checkout instead of a tarball (Dolphin,
PCSX-Redux, Monero), several tarballs on one page (OBS Studio, Hyprland,
libdatachannel), Qt6 (PrismLauncher) or a cross toolchain (MIPSel). Write a
recipe in `pkgs/`, or install the missing toolchain first.

Step 7 is the one people skip. XFCE, Firefox and Calamares link against
libraries the LFS base lacks: `glib-2.0`, `gtk+-3.0`, `x11`, `xrandr`,
`dbus-1`, `libnotify`. `manifest/x11.conf` builds that stack: Xorg and its
libraries, the input stack (`libinput`, `libevdev`, `mtdev`) and the GTK3 chain
(`glib`, `dbus`, `cairo`, `pango`, `gdk-pixbuf`, `atk`, `gtk3`, `libnotify`).
`./blfs.sh check` runs `pkg-config --exists` in the target for each module and
names any that are still missing.

---

## 3. Commands

Run from the `blfs-scripts` directory.

| Command | What it does |
|---|---|
| `./blfs.sh` | interactive menu (dialog, whiptail, or plain text) |
| `./blfs.sh status` | every recorded step: `ok`, `fail`, `running` |
| `./blfs.sh host` | find missing host tools on any distribution |
| `./blfs.sh host --install` | install them with the host package manager |
| `./blfs.sh check` | verify desktop prerequisites in the target |
| `./blfs.sh base [stage]` | run one LFS base stage (default `2`) |
| `./blfs.sh ports` | write PKGBUILDs from `manifest/*.conf` |
| `./blfs.sh deps [group]` | resolved build order; without a group, the cross-group check |
| `./blfs.sh kernel` | install `linux-firmware` and `dracut` |
| `./blfs.sh initramfs` | build `/boot/initramfs-<kver>.img` with dracut |
| `./blfs.sh multilib` | build the 32-bit runtime and its X libraries |
| `./blfs.sh drivers` | build NVIDIA and `broadcom-wl` |
| `./blfs.sh x11` | Xorg, the input stack and the GTK3 libraries |
| `./blfs.sh desktop` | XFCE 4.20 + goodies + LightDM |
| `./blfs.sh extras` | the application set |
| `./blfs.sh qt6` | Qt6 base: Core, Gui, Widgets and Network |
| `./blfs.sh slfs` | the Supplemental Linux From Scratch set |
| `./blfs.sh installer` | Calamares + install the preset |
| `./blfs.sh iso [file.iso]` | build the hybrid ISO |
| `./blfs.sh all [file.iso]` | host + ports + base + all groups + initramfs + ISO |
| `./blfs.sh clean` | remove `work/`, `state/`, `logs/` (asks first) |

Variables: `LFS` (`/mnt/lfs`), `MULTILIB` (`0`), `FORCE` (`0`), `KERNEL`
(`7.3.8`).

First run:

```sh
cd blfs-scripts
./blfs.sh host --install
./blfs.sh ports
sudo LFS=/mnt/lfs ./blfs.sh base 2
sudo ./blfs.sh base kernel
sudo ./blfs.sh kernel
sudo ./blfs.sh initramfs
./blfs.sh check
sudo ./blfs.sh x11
sudo ./blfs.sh desktop
sudo ./blfs.sh extras
sudo ./blfs.sh slfs
sudo ./blfs.sh installer
sudo ./blfs.sh iso /tmp/stormfs.iso
```

The base stages `sources`, `1`, `2`, `3`, `kernel` belong to
`../lfs-scripts/bootstrap.sh`: run `export LFS=/mnt/lfs`,
`./lfs-scripts/bootstrap.sh sources`, `./lfs-scripts/bootstrap.sh 1`, then
`sudo ./lfs-scripts/bootstrap.sh 2`. `./blfs.sh base <stage>` passes the stage
through and sets `LFS` and `KERNEL`.

---

## 4. State, logs, resume

| Path | Contents |
|---|---|
| `state/build.state` | one `key=state` line per step: `ok`, `fail`, `running` |
| `logs/pkg/<name>.log` | full output of one package build |
| `work/ports/<name>/PKGBUILD` | generated recipe, copied into the target |
| `cache/` | downloads kept between runs |

```text
host=ok
pkg:thunar=fail
```

Each package is a step named `pkg:<name>`. The next run skips `ok` steps and
reruns `fail` or `running` ones, so the same command finishes the job:

```sh
sudo ./blfs.sh desktop        # resumes
sudo FORCE=1 ./blfs.sh desktop  # rebuilds everything
```

A step is `ok` only when build and install both finished. A failed build never
leaves a half-installed package: `makepkg` aborts before `pacman` runs.

---

## 5. Adding a package

### Hand-written recipe

Put it at `pkgs/<name>/PKGBUILD`, then add one line to `manifest/blfs.conf`:
`extras|mypackage|pkgs`. Use this for prebuilt binaries, kernel modules and
custom install layouts.

Recipe rules:

* `options=('!strip')` for prebuilt binaries;
* no `sudo` - builds run as the unprivileged `pacman` user;
* no systemd units - ship a SysVinit script instead;
* a pinned `sha256sums`, or `SKIP` with a comment when upstream publishes none;
* `package()` never touches the network.

### Generated recipe

One line per package in `manifest/<file>.conf`:

```text
name|version|url|sha256|depends|description|configure-options|build-env
```

| Field | Example | Notes |
|---|---|---|
| `name` | `xfce4-panel` | also the pacman package name |
| `version` | `4.20.8` | becomes `pkgver` |
| `url` | `https://archive.xfce.org/src/xfce/xfce4-panel/4.20/xfce4-panel-4.20.8.tar.bz2` | the tarball, not the page |
| `sha256` | `a1b2...` | hash of that tarball |
| `depends` | `exo garcon libxfce4ui` | space separated, may be empty |
| `description` | `XFCE panel` | `pkgdesc` |
| `configure-options` | `--disable-static` | appended to `./configure` |
| `build-env` | `CFLAGS="-m32 -O2"` | exported before the build, may be empty |

Then `./blfs.sh ports` writes `work/ports/<name>/PKGBUILD`, and the group build
installs it. The generated recipe inspects the source and picks the build
system: `meson.build` and no `configure` -> meson + ninja; `CMakeLists.txt` and
no `configure` -> cmake; anything else -> `./configure` + `make`. One template
therefore covers the whole XFCE tree, where 4.20 and 4.21 components differ. The
file is rewritten only when its content changes, so makepkg's checksum cache
stays valid.

| Manifest | Contents |
|---|---|
Manifests: `manifest/x11.conf` (Xorg and GTK3), `manifest/xfce.conf` (XFCE 4.20
core and goodies), `manifest/slfs.conf`
(Supplemental LFS), `manifest/lib32.conf` (32-bit libraries),
`manifest/blfs.conf` (build groups).
The `depends` column is used, not just documentation. `group_members` sorts
each manifest by it, so a line added in the wrong place still builds after
what it needs; a dependency the manifest does not list is taken as provided by
the base system or an earlier group. On a cycle the rest keeps file order and
a warning names the file. `./blfs.sh deps` checks every group: if a package
needs one that a later group builds, it prints the pair and returns 1, and
`./blfs.sh ports` shows the same warning. `./blfs.sh deps slfs` prints the
order for one group.

`manifest/blfs.conf` has three columns: `group|package-or-manifest|where`,
where `where` is `pkgs` or `manifest:<file>`. Groups run in this order:
`kernel`, `drivers`, `x11`, `multilib`, `desktop`, `extras`, `qt6`, `slfs`,
`installer`. A group may use what
the group before it installed. Add one line to add a package; never reorder
lines inside a group, because that order is the build order.

---

## 6. Multilib

`MULTILIB=1` builds the 32-bit runtime. It is off by default. 32-bit libraries
go to `/usr/lib32`; 64-bit ones stay in `/usr/lib`.

The group runs after `x11`, because the 32-bit X libraries link against
libxcb and libX11. Build order: `lib32-gcc-bootstrap` (temporary 32-bit libgcc
and start files; the base gcc may be 64-bit only), `lib32-glibc` (32-bit C
library and dynamic loader matching glibc `2.44`), `gcc-multilib` (rebuilds
`gcc` with `--enable-multilib --with-multilib-list=m32,m64` and replaces the
64-bit only base gcc), then `lib32-runtime`: zlib, libpng, expat, libffi, pcre2, glib,
freetype, fontconfig, and the X client libraries (`libXau`, `libXdmcp`,
`libxcb`, `libX11`, `libXext`, `libXrender`, `libXfixes`, `libXi`, `libXtst`,
`libXrandr`, `libXcursor`, `libXinerama`, `libXcomposite`, `libXdamage`).
Each row has the same version and hash as its 64-bit partner in `x11.conf`, or
as the LFS base for zlib, libffi and pcre2.
`xorgproto`, `xtrans` and `xcb-proto` are not built a second time: the 32-bit
builds use the headers and `.pc` files from the 64-bit packages.

`lib32-glib` is the one meson row. It needs a relative libdir (`--libdir=lib32`,
not `/usr/lib32`) and turns off the features that would need a 32-bit library
the set does not have: `-Dlibmount=disabled -Dselinux=disabled`. Its
dependencies are zlib, libffi and pcre2, which is what the GLib page calls
Required.

Test the compiler after the group: `gcc -m32 -print-libgcc-file-name` must end
in `/32/libgcc.a`, and `gcc -m32 -o /tmp/t /tmp/t.c && /tmp/t` must work. The
`lib32-glibc` recipe keeps `gnu/stubs-32.h` and `gnu/lib-names-32.h` in
`/usr/include/gnu`; `gcc-multilib` needs them for its 32-bit target libraries.
`lib32-nvidia-utils` needs only `lib32-glibc`, because
the driver ships its own 32-bit `libGL`, `libEGL` and `libnvidia-*`.

The 32-bit X libraries link against `libxcb` and `libX11`, so the group runs
after `x11`. A 32-bit program that needs X finds `lib32-libX11` and the
extension libraries listed above, and a 32-bit program that needs GLib finds
`lib32-glib`. `lib32-alsa-lib`, `lib32-libpulse`, `lib32-gtk3` and the 32-bit
3D libraries are not in the set yet: add a row to `manifest/lib32.conf` and it
joins the group in dependency order.

---

## 7. Kernel modules and NVIDIA

The NVIDIA recipe builds its kernel module at install time from
`/lib/modules/<version>/build` **inside the target**, and picks the newest
version when several exist. The build runs in a chroot, so `uname -r` reports the
**host** kernel: never use it in a recipe. Driver version is `620.85.02`, and
`lib32-nvidia-utils` takes its 32-bit libraries from the same `.run` file, so
both packages share a `pkgver`.

---

## 8. Bootloaders and the ISO

`iso/mkiso.sh` builds one hybrid image that boots on both firmware types:

| Firmware | Bootloader | Files |
|---|---|---|
| BIOS | syslinux / isolinux | `isolinux/isolinux.bin`, `isolinux.cfg` |
| UEFI | GRUB EFI | `efi/boot/bootx64.efi`, `boot/grub/grub.cfg` |

The root filesystem is packed as `boot/rootfs.sfs` with `mksquashfs`, and a live
initramfs boots it.

```sh
sudo ./blfs.sh iso /tmp/stormfs.iso
sudo sh iso/mkiso.sh --rootfs /mnt/lfs --output /tmp/stormfs.iso
```

The ISO build keeps its own step state under `work/`, so a failed `mksquashfs`
or `xorriso` run resumes with the same command. Test with
`./iso-builder/run_qemu /tmp/stormfs.iso`.

---

## 9. Calamares preset

`./blfs.sh installer` builds Calamares 3.3.14, then runs
`sh calamares/install-preset.sh /mnt/lfs`. That copies settings and branding
into `/etc/calamares` in the target. The preset is for this system only: pacman
as package manager, SysVinit as init, LightDM as display manager, XFCE as
session.

---

## 10. Troubleshooting

**`Package requirements (gtk+-3.0) were not met`**
The graphics stack is incomplete. Run `./blfs.sh check`, then build the missing
modules from the BLFS book. Do not install a distribution's `gtk3` into the
target: paths and versions differ.

**`ERROR: One or more files did not pass the validity check`**
Checksum mismatch: upstream replaced the tarball (update `sha256` in the
manifest), the download is truncated (delete it from `cache/`), or a generated
PKGBUILD was edited by hand (edit the manifest, run `./blfs.sh ports`).

**`error: target not found: <name>`**
`mkpkg` adds the built package to the local repo first. A missing target means
the build never finished or `repo-add` did not run. Read
`logs/pkg/<name>.log`.

**`/usr/lib/libfoo.so exists in filesystem`**
Two packages ship the same file, or an old `make install` left files behind.
`pacman -Qo /usr/lib/libfoo.so` names the owner. If nobody owns it, remove it and
rebuild; if another package owns it, this recipe must not ship that file.

**`pkg-config` finds host libraries**
You are outside the chroot. `blfs.sh` builds through `chroot`; use the driver.

**`mount: /mnt/lfs/dev: target is busy`**
A failed build left mounts behind:
`sudo umount -R /mnt/lfs/run /mnt/lfs/sys /mnt/lfs/proc /mnt/lfs/dev`.
`blfs.sh` mounts `/dev`, `/proc`, `/sys`, `/run` before a group and unmounts them
after; a hard exit can skip that.

**A group failed but the last log looks fine**
A group stops at the first failing package; later ones never ran, so they have no
state line. Check `tail -n 60 logs/pkg/<name>.log`, fix it, rerun the group.

---

## 11. What is not verified

* **No end-to-end build.** No package was compiled. Recipes got a syntax check
  and their URLs were tested, nothing more.
* **The BLFS graphics stack is not included.** Xorg, GTK3, dbus and fonts still
  come from the BLFS book, which is days of building on its own.
* **Calamares is configuration only.** The preset assumes the modules ship with
  Calamares 3.3.14. No install was run.
* **The ISO** scripts build an image but were not booted. BIOS and UEFI paths are
  written, not tested on hardware.
* **`./blfs.sh squash`** is in the usage text but has no handler yet; use
  `./blfs.sh iso`. **Multilib needs a multilib gcc**, and the default base `gcc`
  disables multilib, so `MULTILIB=1` needs a base rebuild first.
* **Wine 32-bit programs** depend on the Wine configuration in the recipe.
  64-bit programs work without multilib; 32-bit ones may not.
