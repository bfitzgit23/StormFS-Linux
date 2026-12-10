# Chapter 4: The apt-scripts Tree

## Layout

```text
apt-scripts/
├── apt.sh                 the driver: menu, groups, resume, ISO
├── lib/common.sh          logging, step state, chroot helper, downloader
├── lib/tui.sh             dialog / whiptail / plain-text menus
├── lib/deps.sh            host tools, including dpkg-dev and fakeroot
├── lib/ports.sh           manifest row -> work/ports/<name>/build.sh
├── lib/deb.sh             the in-target helper: fetch, build, pack, install
├── manifest/blfs.conf     groups and order for this tree
└── pkgs/<name>/build.sh   hand-written recipes
```

The package tables are read from `../blfs-scripts/manifest`. A file with the
same name in `apt-scripts/manifest/` overrides one table for this tree only.

## Commands

| Command | What it does |
|---|---|
| `./apt.sh` | interactive menu (`dialog`, `whiptail`, or plain text) |
| `./apt.sh status` | every recorded step: `ok`, `fail`, `running` |
| `./apt.sh host` | find missing host tools |
| `./apt.sh host --install` | install them with the host package manager |
| `./apt.sh check` | verify the desktop prerequisites in the target |
| `./apt.sh base [stage]` | run one LFS base stage (default `2`) |
| `./apt.sh ports` | write the deb ports from the tables |
| `./apt.sh deps [group]` | resolved order; without a group, the cross-group check |
| `./apt.sh repo` | rebuild `Packages` and the sources.list entry |
| `./apt.sh pm` | build dpkg and apt |
| `./apt.sh x11` | Xorg, the input stack, GTK3 and dbus |
| `./apt.sh multilib` | the 32-bit runtime, needs `MULTILIB=1` |
| `./apt.sh desktop` | XFCE 4.20 and the goodies |
| `./apt.sh slfs` | the Supplemental LFS set |
| `./apt.sh iso [file]` | build the hybrid ISO |
| `./apt.sh all [file]` | host + ports + base + all groups + ISO |
| `./apt.sh clean` | remove `work/`, `state/` and `logs/` (asks first) |

Environment variables: `LFS` (`/mnt/lfs`), `MULTILIB` (`0`), `FORCE` (`0`),
`APT_REPO` (`/srv/apt/repo`), `SHARED_MANIFEST`, `TUI`, `NO_COLOR`.

## State and resume

Each package is one step:

```text
pkg:dpkg=ok
pkg:glib=ok
pkg:xfce4-panel=fail
```

Re-running a group skips `ok` steps and repeats `fail` and `running` ones. The
full output of each build is in `logs/pkg/<name>.log`. `FORCE=1` rebuilds
everything in the group.

A step is `ok` only when the build, the pack and the install all finished. The
difference from the pacman tree: a failed `apt-get install` leaves the package
unpacked but unconfigured, so the next attempt must repair it. The log tells
you which of the two happened.

## Hand-written recipes

| Recipe | Why |
|---|---|
| `pkgs/dpkg` | the package manager itself; needs configure switches |
| `pkgs/apt` | cmake feature choices; must be built after dpkg |
| `pkgs/dbus` | needs a `messagebus` user, machine-id, SysVinit script and postinst |
| `pkgs/lib32-glibc` | second glibc pass with a custom loader path |

Everything else is generated from a table row. A hand-written recipe sets the
same variables a generated one does, then does its own build:

```sh
. /sources/apt-build/deb.sh
deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_build "$_src"
...
deb_pack "$stage"
deb_index
deb_install_deb
```

## Not converted yet

These recipes exist only as PKGBUILDs in `../blfs-scripts/pkgs`, because they
are prebuilt binaries or vendor bundles:

linux-firmware, dracut, nvidia, lib32-nvidia-utils, broadcom-wl,
ttf-liberation, ttf-dejavu, lightdm, lightdm-gtk-greeter, firefox-bin,
chromium-bin, libreoffice-bin, wine-staging, winetricks, virtualbox, gparted,
mintstick, discord, rustdesk-bin, oh-my-bash, qtbase, go-bin, jdk-bin,
rust-bin, calamares.

Write `pkgs/<name>/build.sh`, add `<group>|<name>|pkgs` to
`manifest/blfs.conf`, and it joins the group. A vendor `.deb` (discord,
rustdesk) is the easiest to convert: unpack it with `dpkg-deb -x` into the
staging directory and write the control file yourself.

## Adding a package

A package with a normal tarball is one row in the shared table, then:

```sh
./apt.sh ports
./apt.sh deps
sudo ./apt.sh <group>
```

A group stops at the first failing package. Everything after it has no state
line, so look for the failure, not for the last log.

## Where the two drivers differ

`lib/deb.sh` is the counterpart of `makepkg`. It has no equivalent of
`makepkg.conf`, no build user and no `PKGDEST`: the build runs as root inside
the chroot and writes straight into `/srv/apt/repo`.

That is simpler and less safe than the pacman path. If you extend this tree,
keep one rule from `mkpkg`: never let `make install` touch the target. Always
install with `DESTDIR` into the staging tree, then pack.
