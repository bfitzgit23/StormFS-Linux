# Chapter 14: The Calamares Installer

## The installer group

```sh
# ./blfs.sh installer
```

The group has one package, `calamares` 3.3.14, and one step that is not a
package: after the build, the driver copies the StormFS preset into
`/etc/calamares`. Both are recorded in the state file:

```text
pkg:calamares=ok
installer:preset=ok
```

Calamares is a framework, not an installer for one distribution. It reads YAML
settings and a module list, then runs those modules in the target. Everything
distribution-specific - branding, the module order, the pacman step, the SysV
step - is configuration, and that configuration is what this chapter is about.

## Building Calamares

```sh
cmake -S . -B build -G Ninja \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_INSTALL_PREFIX=/usr \
	-DCMAKE_INSTALL_SYSCONFDIR=/etc \
	-DINSTALL_CONFIG=OFF \
	-DWITH_QT6=ON \
	-DBUILD_TESTING=OFF
ninja -C build
```

`-DINSTALL_CONFIG=OFF` is the important one. With it, the package installs the
binaries, the libraries and the stock modules, but it does not install its
sample `/etc/calamares`. The StormFS preset owns that directory instead. A
package that installed both would leave the installer with the wrong settings
whenever the preset and the package disagreed.

### Qt6 or Qt5

Calamares builds against either. The PKGBUILD guesses:

```sh
qt6=${CALAMARES_QT6:-auto}
if [ "$qt6" = auto ]; then
	if pkg-config --exists Qt6Core 2>/dev/null; then qt6=1; else qt6=0; fi
fi
```

On this tree the answer is Qt6, because chapter 12 built `qtbase` before this
group. Qt5 also works if that set is installed; force it with
`CALAMARES_QT6=0`.

### Dependencies

The PKGBUILD lists `qt5-base`, `qt5-svg`, `qt5-declarative`, `yaml-cpp`,
`kpmcore`, `parted`, `python`, `polkit-qt-1`, `boost-libs`, `util-linux` and
`libxcrypt`. Only `qtbase` (for the Qt6 path) is a package this tree builds.
The rest come from a BLFS chapter and must be installed before this group:

```sh
# pacman -Q kpmcore yaml-cpp boost-libs parted
```

`kpmcore` is the partition-management library Calamares uses for its partition
module, and `polkit-qt` is what its privilege escalation links against. If one
is missing, cmake stops with a package name - that is the fastest failure in
this whole tree, so read it.

## The preset

`blfs-scripts/calamares/` is the configuration tree. `install-preset.sh
<rootfs>` copies it to `<rootfs>/etc/calamares` and is idempotent: run it twice
and you get the same files. `blfs.sh installer` runs it for you.

| Path | Purpose |
|---|---|
| `settings.conf` | module sequence and branding name |
| `branding/storm/branding.desc` | product name, palette, window size |
| `branding/storm/show.qml` | the slideshow, `slideshowAPI: 2` |
| `branding/storm/logo.png`, `welcome.png` | the StormFS art |
| `modules/*.conf` | configuration for every module in the sequence |
| `scripts/*.sh` | helpers for the three shellprocess instances |
| `stormfs-packages.conf` | optional extra packages, empty by default |
| `stormfs-installer.desktop` | launcher for the live session |

The script checks one thing before it copies: `componentName` in
`branding.desc` must be `storm`, because that is the directory name Calamares
looks for. It also warns if a module config mentions `systemctl`, which would
be a systemd step in a SysVinit system.

## The module sequence

`settings.conf` runs show pages first, then the work, then a final page:

```text
show: welcome, locale, keyboard, partition, users, summary

exec: partition, mount, unpackfs
      machineid, fstab
      locale, keyboard, localecfg, hwclock, users
      networkcfg
      shellprocess@pacman
      displaymanager, shellprocess@sysv-services
      shellprocess@initramfs
      grubcfg, bootloader
      removeuser, umount

show: finished
```

Three details are worth knowing:

* `unpackfs` copies `/run/stormfs/rootfs.squashfs` into the target. That is the
  file the live medium publishes (chapter 15). Change the path in
  `modules/unpackfs.conf` if your ISO puts it somewhere else; nothing else in
  the preset refers to it.
* `shellprocess@initramfs` runs *before* `grubcfg` and `bootloader`, because
  `grub-mkconfig` only writes an `initrd` line for a file that already exists
  in `/boot`.
* `disable-cancel-during-exec: true`, so the user cannot stop the installer in
  the middle of `unpackfs` and leave a half-written target.

## Three steps that are not stock modules

Calamares 3.3 has no pacman module and no SysVinit service module. Both are
the stock `shellprocess` module with an instance id, plus a shell helper:

| Instance | Script | What it does |
|---|---|---|
| `shellprocess@pacman` | `scripts/pacman-target.sh` | `pacman --root <target> -S` from `/etc/calamares/stormfs-packages.conf`; empty list means no-op |
| `shellprocess@sysv-services` | `scripts/sysv-enable.sh` | `rc<level>.d` links for dbus, alsa, cups, bluetooth, network and lightdm, and `id:5:initdefault:` in `/etc/inittab` |
| `shellprocess@initramfs` | `scripts/initramfs-rebuild.sh` | rebuilds the target initramfs with dracut or mkinitramfs; exits 0 when neither exists |

No C++ module is added, so the package is the unmodified Calamares build. That
is why the group works with the stock source and a stock `makepkg`.

`stormfs-packages.conf` is the hook for extra packages: a package name per
line, installed with `pacman --root` after the base is unpacked. It ships
empty, so the step succeeds and does nothing.

## Branding

`branding.desc` uses the StormFS palette (`#0a192f`, `#112240`, `#64ffda`,
`#e6f1ff`), its own window size, `welcomeStyleCalamares: false` and
`welcomeExpandingLogo: true`. The product string is "StormFS 1.0". The grep
that matters:

```sh
# grep componentName /etc/calamares/branding/storm/branding.desc
componentName: storm
```

## Running it

On the live system, the installer is in the application menu
(`stormfs-installer.desktop`) and on the command line:

```sh
# calamares
```

To keep a log while you test:

```sh
# calamares -d 2>&1 | tee /var/log/calamares.log
```

Run it from a terminal rather than from the menu when something fails: the
module that failed and the file it read are in the first lines of the error,
and the summary page is gone after a reboot.

## What the installer does not do

It does not partition for you beyond its own partition module, it does not
decrypt a root you made yourself, and it does not migrate a system: it unpacks
the ISO's root filesystem onto a disk and writes a bootloader. That is the
design - the same rootfs that runs live is the one that gets installed.

> **Not verified:** Calamares was not built and the preset was not run here.
> The module names match Calamares 3.3.14, `settings.conf` parses as YAML, and
> the three helpers pass `sh -n`, but no install has been done with this
> installer.
