# Chapter 3: Preparing the Host and the Target

Two machines take part in this build: the **host**, which runs the scripts, and
the **target**, which is the new system at `$LFS`. Most failures in a first
build are a missing host tool or a target that is not mounted, so check both
before you start.

## The target

The target is a finished system from `../lfs-scripts`: the LFS book, pacman
edition, SysVinit. Before this book touches it, it must have:

| Path | Comes from | Used for |
|---|---|---|
| `/usr/bin/pacman` | the base, chapter 7 | installs every package here |
| `/usr/bin/gcc`, `/usr/bin/make` | the base, chapter 8 | native builds |
| `/usr/bin/mkpkg` | `lfs-scripts/files/mkpkg` | one package, one call |
| `/srv/pacman/repos/lfs` | the base | the local repository |
| `/etc/pacman.conf` | the base | the `[lfs]` entry and `makepkg` user |
| `/etc/rc.d/init.d/` | the base (LFS bootscripts) | SysV services |

If `mkpkg` is missing, `blfs.sh` copies it from
`../lfs-scripts/files/mkpkg` on the first package and says so. If pacman
itself is missing, the base build did not finish.

Check it:

```sh
# chroot "$LFS" pacman -Q gcc pacman sysvinit lfs-bootscripts
# ls "$LFS/srv/pacman/repos/lfs"
# test -x "$LFS/usr/bin/mkpkg" && echo mkpkg ok
```

## Mounting

`blfs.sh` mounts and unmounts what a build needs on its own, around every group
and every command that runs inside the target:

```sh
# mount --bind /dev  "$LFS/dev"
# mount -t proc  proc  "$LFS/proc"
# mount -t sysfs sysfs "$LFS/sys"
# mount -t tmpfs tmpfs "$LFS/run"
```

The mount is skipped when the path is already mounted, and all four are
unmounted when the group ends, including after a failure. Do not mount
`/dev/pts` or `/proc` a second time by hand; a double mount makes the unmount
fail and the next run report "target is busy".

The target must not be in use by anything else. A chroot shell left open, a
`tail -f` on a log inside the target, or a second `blfs.sh` run is enough to
make an install fail with a busy file.

This book starts from a mounted target. If the partition does not exist yet,
`../lfs-scripts/bootstrap.sh disk /dev/sdX` writes the partition table, the
filesystems and both mounts for you (it erases the disk; see the LFS book,
[chapter 3](../../lfs-pacman/chapters/03-preparing-the-host.md)).

## Disk and memory

| Part | Space | Note |
|---|---|---|
| base system | 12 GB | LFS book, chapter 8 |
| `x11` | 1.5 GB | Xorg, GTK3, the fonts |
| `desktop` | 1.2 GB | XFCE, LightDM |
| `extras` | 3 GB | browsers, office, Wine |
| `qt6` | 2 GB | the qtbase module and its build tree |
| `slfs` | 2 GB | 140 packages, Rust crates included |
| `kernel` | 1.5 GB | linux-firmware is the bulk |
| `multilib` | 400 MB | 22 libraries plus glibc |

Keep **60 GB** free for a full build with the extras, and more if you keep the
old packages: a rebuilt package is a new file in `/srv/pacman/repos/lfs` with
the same name, and the previous one stays until you remove it.

Memory: 8 GB is enough. `makepkg` uses every core it can find, and a `-j` value
higher than the number of cores only costs memory. If a large C++ package
(LibreOffice, Qt) runs out of memory, limit the job count for that build:

```sh
# MAKEFLAGS=-j4 ./blfs-scripts/blfs.sh extras
```

## Host tools

The host does three jobs: it runs the shell scripts, it packs the ISO, and it
holds the editor you read this in. It does not compile the target packages;
the target's own gcc does that inside the chroot. The host still needs a few
tools for the ISO and for file checks.

```sh
$ ./blfs-scripts/blfs.sh host
```

That prints a table of what is present and what is missing. To install the
missing ones with the host's own package manager:

```sh
$ sudo ./blfs-scripts/blfs.sh host --install
```

The list it checks:

```text
gcc make pkgconf m4 flex bison gawk texinfo gettext patch tar xz zstd
curl wget rsync cpio bc perl python3 dialog xorriso squashfs-tools mtools
dosfstools grub mountpoint
```

`lib/deps.sh` knows `apt-get`, `dnf`, `yum`, `pacman`, `zypper`, `apk`,
`xbps-install`, `emerge`, `slapt-get`, `eopkg` and `brew`, and it maps a tool
name to the right package name for each (for example `pkgconf` is
`pkg-config` on Debian, and `grub-mkimage` comes from `grub-pc-bin`). On an
unknown distribution it prints the list and stops.

The ISO step is the one that needs the extras: `xorriso`, `mksquashfs`,
`grub-mkimage`, `grub-mkrescue`, `mtools` and `mkfs.vfat`. You can build every
package without them and install them later, before `blfs.sh iso`.

## Checking the desktop prerequisites

After the `x11` group, ask the target whether the modules the desktop needs are
visible:

```sh
$ ./blfs-scripts/blfs.sh check
```

It runs `pkg-config --exists` inside the target for `glib-2.0`, `gtk+-3.0`,
`x11`, `xrandr`, `dbus-1` and `libnotify`, and names the ones that are missing:

```text
warn missing pkg-config modules: gtk+-3.0 libnotify
warn build the X11 and desktop stack first: './blfs.sh x11', then './blfs.sh desktop'
```

A missing module here means the XFCE configure step fails later, one package
at a time, with a longer version of the same message. Fix it before the
`desktop` group.

## Network

The target needs the network while packages build, not only while they
download:

* every tarball is fetched by `makepkg` from the URL in its PKGBUILD;
* the Rust packages in the SLFS group run `cargo build`, and cargo fetches
  crates from crates.io;
* the `extras` bundles download their own payload at first launch (Discord is
  a 4.6 MB bootstrapper).

A host-only mirror is not enough. If the build machine has no internet, fill
`/srv/pacman/sources` first by hand and point `SRCDEST` at it.

## Where the scripts write

| Path | Contents | Safe to delete |
|---|---|---|
| `blfs-scripts/work/` | generated PKGBUILDs, join files, ISO scratch | yes |
| `blfs-scripts/state/build.state` | one line per finished step | yes, but all steps run again |
| `blfs-scripts/logs/pkg/<name>.log` | the full output of each build | yes |
| `blfs-scripts/iso/` | finished ISO images | yes |

No build writes into `$LFS` outside `/sources`, `/var/cache/pacman`,
`/srv/pacman/repos/lfs` and the installed files themselves.

## Next

[Manifests and Generated Ports](04-manifests-and-ports.md) explains the table
format that drives step 3.
