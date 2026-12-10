# Chapter 8: Groups and Build Order

## The group table

`apt-scripts/manifest/blfs.conf` has three columns:

```text
group|package-or-manifest|where
```

| Group | Lines | Builds |
|---|---|---|
| `pm` | 2 | `dpkg`, `apt` |
| `x11` | 2 | `manifest:x11.conf`, `dbus` |
| `multilib` | 2 | `lib32-glibc`, `manifest:lib32.conf` |
| `desktop` | 1 | `manifest:xfce.conf` |
| `slfs` | 1 | `manifest:slfs.conf` |

The order is the order `./apt.sh all` uses, and it is the order the groups must
run in:

* `pm` first: every later package is installed with apt.
* `x11` after `pm`: GTK3 needs dbus, and dbus is installed with apt.
* `multilib` after `x11`: the 32-bit X libraries link against the 64-bit ones.
* `desktop` after `x11`: XFCE needs GTK3 and dbus.
* `slfs` last: it uses GTK3, X11 and (via Rust) the base toolchain.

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
# --- fonts: fontconfig has no faces of its own ---------------------------
desktop|ttf-fonts|manifest:fonts.conf
```

The group name is what `./apt.sh <name>` runs, so also add it to `GROUPS` in
`apt.sh` and to the menu if you want it there. Two things must be true:

1. every package in the group is in `work/ports` (run `./apt.sh ports`),
2. no package in the group needs a package a later group builds.

## Groups you cannot run yet

The pacman tree has `kernel`, `drivers`, `extras`, `qt6` and `installer`. This
tree does not, because their recipes are still PKGBUILDs
([Chapter 4](04-apt-scripts-tree.md)). If you need one of those packages,
build it from `../blfs-scripts` or write the `build.sh` first.

That means a full apt system currently has no LightDM, no browser and no
installer. The desktop group installs XFCE and its session files; starting it
from a console works:

```sh
chroot /mnt/lfs startxfce4
```

## Time and disk

| Group | Time | Disk |
|---|---|---|
| `pm` | 10-20 min | 100 MB |
| `x11` | 1-2 h | 1.5 GB |
| `multilib` | 20-40 min | 400 MB |
| `desktop` | 1-2 h | 1.2 GB |
| `slfs` | 2-4 h | 2 GB |

Keep 40 GB free. The repository keeps every `.deb` it built, so a rebuilt group
uses more disk than the first one ([Chapter 6](06-repository-and-sources.md)).
