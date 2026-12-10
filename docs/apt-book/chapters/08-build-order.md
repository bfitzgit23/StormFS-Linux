# Chapter 8: Groups and Build Order

## The group table

`apt-scripts/manifest/blfs.conf` has three columns:

```text
group|package-or-manifest|where
```

| Group | Lines | Builds |
|---|---|---|
| `pm` | 2 | `dpkg`, `apt` |
| `kernel` | 2 | `linux-firmware`, `dracut` |
| `drivers` | 2 | `nvidia`, `broadcom-wl` |
| `x11` | 4 | `manifest:x11.conf`, `dbus`, `ttf-liberation`, `ttf-dejavu` |
| `multilib` | 3 | `lib32-glibc`, `manifest:lib32.conf`, `lib32-nvidia-utils` |
| `desktop` | 3 | `manifest:xfce.conf`, `lightdm`, `lightdm-gtk-greeter` |
| `extras` | 11 | Firefox, Chromium, LibreOffice, Wine, winetricks, VirtualBox, gparted, mintstick, Discord, RustDesk, oh-my-bash |
| `qt6` | 1 | `qtbase` |
| `slfs` | 4 | `go-bin`, `jdk-bin`, `rust-bin`, `manifest:slfs.conf` |
| `installer` | 1 | `calamares` |

The order is the order `./apt.sh all` uses, and it is the order the groups must
run in:

* `pm` first: every later package is installed with apt.
* `kernel` and `drivers` after `pm`: the firmware blobs and the GPU driver do
  not need X, and the 32-bit NVIDIA libraries in `multilib` need the driver.
* `x11` after `kernel` and `drivers`: GTK3 needs dbus, and dbus is installed
  with apt.
* `multilib` after `x11`: the 32-bit X libraries link against the 64-bit ones.
* `desktop` after `x11`: XFCE needs GTK3 and dbus; LightDM and its greeter need
  the same.
* `extras` after `desktop`: the browsers, office and Wine link the GTK3 and
  X11 libraries, and gparted needs the desktop toolchain.
* `qt6` after `extras`: qtbase links xcb, glib and dbus.
* `slfs` after `qt6`: PrismLauncher in the SLFS set needs Qt6.
* `installer` last: Calamares needs Qt6 and the desktop libraries.

## The dependency check

`./apt.sh deps` answers one question: does any package need something a later
group builds? A yes here means a failed install in the middle of a group.

```sh
$ ./apt.sh deps
warn lib32-glib (group multilib) needs lib32-pcre2, which group x11 builds later
```

`./apt.sh deps <group>` prints the resolved order for one group:

```sh
$ ./apt.sh deps multilib
lib32-glibc
lib32-zlib
lib32-libpng
lib32-expat
lib32-libffi
lib32-pcre2
lib32-glib
lib32-freetype2
...
```

## How the order inside a group is decided

`group_members` sorts each table by its `depends` column before anything is
built. A row added in the wrong place still builds after what it needs. A
dependency the table does not list is taken as provided by the base or by an
earlier group.

A cycle does not stop the build: the rest keeps file order and a warning names
the file. Fix it; a cycle is almost always a wrong row.

## Running one group

```sh
sudo ./apt.sh x11
sudo ./apt.sh desktop
```

A group mounts `/dev`, `/proc`, `/sys` and `/run` under the target, builds each
package in a chroot and unmounts them after. Each package is one step in
`state/build.state`:

```text
pkg:dpkg=ok
pkg:glib=fail
```

The group stops at the first failure, so later packages have no state line.
Fix the log and re-run the same command; finished steps are skipped.

## Running everything

```sh
sudo ./apt.sh all /tmp/stormfs-apt.iso
```

That runs `host --install`, `ports`, the base if `/mnt/lfs/usr/bin` is missing,
every group, and then the ISO. It is the command for an unattended rebuild, not
for the first attempt: read each group's log the first time.

## Adding a group

A group is a set of lines with the same first column, inserted in the right
place in the file:

```text
# --- extras: browsers, office, Windows layer ------------------------------
extras|firefox-bin|pkgs
```

The group name is what `./apt.sh <name>` runs, so also add it to `GROUPS` in
`apt.sh` and to the menu if you want it there. Two things must be true:

1. every package in the group is in `work/ports` (run `./apt.sh ports`),
2. no package in the group needs a package a later group builds.

## The order is the pacman order

The ten groups here are the pacman tree's nine groups plus `pm` in front. Every
package the pacman tree has also has a `build.sh` here, so the two trees can
build the same system ([Chapter 4](04-apt-scripts-tree.md)).

Seven hand-written recipes need libraries that no table in either tree lists.
They build only after you install those by hand from BLFS; the recipe header
says which, and the build stops at the first missing module.

```sh
sudo ./apt.sh kernel
sudo ./apt.sh drivers
sudo ./apt.sh extras
```

## Time and disk

| Group | Time | Disk |
|---|---|---|
| `pm` | 10-20 min | 100 MB |
| `x11` | 1-2 h | 1.5 GB |
| `multilib` | 20-40 min | 400 MB |
| `desktop` | 1-2 h | 1.2 GB |
| `qt6` | 2-3 h | 2 GB |
| `slfs` | 2-4 h | 2 GB |
| `installer` | 15-30 min | 200 MB |
| `kernel` | 5 min | 1.5 GB |
| `drivers` | 10-30 min | 400 MB |
| `extras` | 10-20 min | 3 GB |

Keep 40 GB free. The repository keeps every `.deb` it built, so a rebuilt group
uses more disk than the first one ([Chapter 6](06-repository-and-sources.md)).
