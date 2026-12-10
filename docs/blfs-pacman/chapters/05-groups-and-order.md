# Chapter 5: Groups, Order and Resume

## The group table

`manifest/blfs.conf` decides what runs, in what order, and where each package
comes from:

```text
group|package-or-manifest|where
```

`where` is one of two words:

* `pkgs` - the recipe is hand-written in `pkgs/<name>/PKGBUILD`;
* `manifest:<file>` - the group builds every row of that table, sorted by its
  depends column.

The groups, in the order `blfs.sh all` runs them:

| Group | Builds | Lines |
|---|---|---|
| `kernel` | `linux-firmware`, `dracut` | 2 |
| `drivers` | `nvidia`, `broadcom-wl` | 2 |
| `x11` | `x11.conf` (63 rows), `dbus`, the two font families | 4 |
| `multilib` | `lib32-glibc`, `lib32.conf` (22 rows), `lib32-nvidia-utils` | 3 |
| `desktop` | `xfce.conf` (68 rows), `lightdm`, `lightdm-gtk-greeter` | 3 |
| `extras` | Firefox, Chromium, LibreOffice, Wine, VirtualBox, gParted, ... | 11 |
| `qt6` | `qtbase` | 1 |
| `slfs` | `go-bin`, `jdk-bin`, `rust-bin`, `slfs.conf` (140 rows) | 4 |
| `installer` | `calamares` | 1 |

## Why the order is fixed

Each group needs the ones before it:

* **`kernel` first.** It has no dependencies and no X. Doing it early means a
  broken firmware download stops the build before hours of compiling.
* **`drivers` before `x11` and `multilib`.** The NVIDIA libraries are what the
  GL stack and the 32-bit NVIDIA package use. The Broadcom recipe does not need
  X either.
* **`x11` before `multilib`.** The 32-bit X libraries link against their 64-bit
  partners for headers, `.pc` files and, in some cases, symbols.
* **`x11` before `desktop`.** XFCE and LightDM link GTK3, X11 and dbus.
* **`extras` after `desktop`.** The browsers, LibreOffice and Wine link the
  GTK3 and X11 libraries, and gParted wants the desktop toolchain.
* **`qt6` after `extras`.** `qtbase` links xcb, glib and dbus, and nothing in
  `extras` needs Qt, so Qt waits.
* **`slfs` after `qt6`.** PrismLauncher in the SLFS set needs Qt6.
* **`installer` last.** Calamares needs Qt6 and the desktop libraries, and it
  is useless before they exist.

`./blfs-scripts/blfs.sh deps` checks exactly this: does any package need one
that a later group builds?

```sh
$ ./blfs-scripts/blfs.sh deps
ok  every dependency is built in this group or an earlier one
```

A failure names the package and both groups:

```text
warn lib32-glib (group multilib) needs lib32-pcre2, which group x11 builds later
```

That warning means a failed install in the middle of a group. Fix the table or
move the line; do not ignore it.

`./blfs-scripts/blfs.sh deps <group>` prints the order of one group:

```sh
$ ./blfs-scripts/blfs.sh deps x11 | head
util-macros
xorgproto
libXau
libXdmcp
xcb-proto
libxcb
```

## How the order inside a group is decided

The rows of a table are sorted by their depends column before anything builds,
so a row written in the wrong place still builds after what it needs:

```text
pkg_a|...|libX11|...
pkg_b|...|pkg_a|...
```

Row order in the file is a suggestion, not the plan. Two consequences:

* a dependency the table does not list is taken as provided by the base system
  or by an earlier group, and pacman checks it at install time;
* a cycle does not stop the build. The rest keeps file order and a warning names
  the file. A cycle is almost always a wrong row, so fix it.

Hand-written recipes are not sorted. They build in the order their lines appear
in `blfs.conf`, which is why `lightdm` comes before
`lightdm-gtk-greeter`, and `go-bin`, `jdk-bin` and `rust-bin` come before the
SLFS table.

## Running one group

```sh
# ./blfs-scripts/blfs.sh x11
```

That mounts `/dev`, `/proc`, `/sys` and `/run` inside the target, builds each
package in a chroot with `mkpkg`, and unmounts them at the end, even when a
package fails.

`mkpkg /sources/blfs-ports/<name>` does four things per package:

1. runs `makepkg` as the unprivileged `pacman` user,
2. adds the `.pkg.tar.zst` to `/srv/pacman/repos/lfs` with `repo-add`,
3. installs it with `pacman -S --noconfirm`,
4. runs the package's `.install` script inside the target, if it has one.

A package is finished only when all four succeed. A failed `pacman -S` leaves
the build directory in place, so you can inspect what was packed.

## State and resume

Every step is one line in `state/build.state`:

```text
pkg:linux-firmware=ok
pkg:dbus=ok
pkg:glib=fail
pkg:gtk3=running
```

```sh
$ ./blfs-scripts/blfs.sh status
```

Re-running the same command skips `ok` steps and repeats `fail` and `running`
ones. That is how a group of 63 packages continues after one failure: fix the
cause, run the same command, and it starts at the package that failed.

`FORCE=1` rebuilds everything in the group:

```sh
# FORCE=1 ./blfs-scripts/blfs.sh x11
```

Use it when a table changed in a way that a resume would hide, for example a
new configure option for a package that already built.

## Logs

The full output of each package is in `logs/pkg/<name>.log`, with a timestamp
on the first line:

```sh
$ tail -n 30 blfs-scripts/logs/pkg/gtk3.log
```

When a group stops, the driver prints the last 30 lines of the failing log and
stops. The package after it has no state line at all, so do not look for the
last log file: look for the state line that is not `ok`.

## `initramfs` and `installer` are single steps

Two commands are not groups:

* `blfs.sh initramfs` records one step, `initramfs`, and runs
  `/usr/lib/stormfs/initramfs.sh` inside the target;
* `blfs.sh installer` builds the `installer` group and then records
  `installer:preset`, which copies the StormFS settings into
  `/etc/calamares`.

Both skip themselves when their step is already `ok`.

## What `all` does with the order

```sh
# ./blfs-scripts/blfs.sh all /tmp/stormfs.iso
```

runs:

1. `host --install` (a warning, not a stop, if it fails),
2. `ports`,
3. the base stages, only when `/mnt/lfs/usr/bin` is missing,
4. every group in the table above,
5. `initramfs`,
6. the ISO.

The initramfs comes after the groups because dracut arrives in `kernel` and the
kernel modules must already be installed for `dracut` to find them.

## Next

[Kernel Firmware and the Initramfs](06-kernel-and-initramfs.md) starts the
groups.
