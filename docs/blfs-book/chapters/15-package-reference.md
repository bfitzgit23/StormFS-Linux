# Chapter 15: Package Reference

## Groups

`manifest/blfs.conf` defines the groups and their order.

| # | Group | Command | Builds |
|---|---|---|---|
| 1 | `kernel` | `./blfs.sh kernel` | `linux-firmware`, `dracut` |
| 2 | `drivers` | `./blfs.sh drivers` | `nvidia`, `broadcom-wl` |
| 3 | `x11` | `./blfs.sh x11` | `manifest/x11.conf` (63) + `dbus`, two font packages |
| 4 | `multilib` | `MULTILIB=1 ./blfs.sh multilib` | `lib32-glibc`, `manifest/lib32.conf` (22), `lib32-nvidia-utils` |
| 5 | `desktop` | `./blfs.sh desktop` | `manifest/xfce.conf` (68) + `lightdm`, greeter |
| 6 | `extras` | `./blfs.sh extras` | ten application recipes |
| 7 | `qt6` | `./blfs.sh qt6` | `qtbase` 6.12.1 |
| 8 | `slfs` | `./blfs.sh slfs` | three toolchains + `manifest/slfs.conf` (140) |
| 9 | `installer` | `./blfs.sh installer` | `calamares` + the preset |
| 10 | `iso` | `./blfs.sh iso` | the hybrid image |

## Manifest files

| File | Rows | Contents |
|---|---|---|
| `manifest/x11.conf` | 63 | util-macros, xorgproto, the X libraries, the X server, the input stack, GTK3, `libnotify`, the xcb-util set |
| `manifest/xfce.conf` | 68 | XFCE 4.20 core and the goodies set |
| `manifest/slfs.conf` | 140 | the Supplemental LFS packages |
| `manifest/slfs.conf.unsupported` | — | the SLFS pages that are not built, with reasons |
| `manifest/lib32.conf` | 22 | the 32-bit libraries |
| `manifest/blfs.conf` | 20 | groups and build order |

## Hand-written recipes

`pkgs/<name>/PKGBUILD`. These are not generated because they need something a
table cannot express.

| Recipe | Why it is hand-written |
|---|---|
| `dbus` | needs a `messagebus` user, machine-id and a SysVinit script |
| `ttf-liberation`, `ttf-dejavu` | font files with no build system |
| `linux-firmware` | a firmware blob tree |
| `dracut` | ships the initramfs helper `/usr/lib/stormfs/initramfs.sh` |
| `nvidia`, `lib32-nvidia-utils` | kernel module built at install time; 32-bit libraries from one `.run` |
| `broadcom-wl` | out-of-tree driver, 26-file patch set for 5.x to 7.3 |
| `lib32-glibc` | second glibc pass with a custom loader path |
| `qtbase` | Qt's own `configure` with explicit feature switches |
| `lightdm`, `lightdm-gtk-greeter` | configure switches and a SysVinit script |
| `firefox-bin`, `chromium-bin`, `libreoffice-bin`, `discord`, `rustdesk-bin`, `virtualbox`, `mintstick` | prebuilt binaries and vendor bundles |
| `wine-staging`, `winetricks` | staging patch set; a script-only package |
| `gparted`, `oh-my-bash` | configure switches and an install layout a table cannot express |
| `go-bin`, `jdk-bin`, `rust-bin` | prebuilt toolchains |
| `calamares` | cmake options and the preset install |

## State, logs and generated data

| Path | Contents | Safe to delete |
|---|---|---|
| `state/build.state` | one `key=state` line per step | yes |
| `logs/pkg/<name>.log` | full output of one build | yes |
| `work/ports/<name>/PKGBUILD` | generated recipe | yes; `./blfs.sh ports` rebuilds it |
| `cache/` | downloads | yes |
| `iso/` | finished images | yes |

## Environment variables

| Variable | Default | Effect |
|---|---|---|
| `LFS` | `/mnt/lfs` | the target root filesystem |
| `MULTILIB` | `0` | `1` builds the 32-bit group |
| `FORCE` | `0` | `1` rebuilds steps that are already `ok` |
| `KERNEL` | `7.4-rc6` | the kernel version the base stage builds |
| `TUI` | `auto` | `dialog`, `whiptail` or `plain` |
| `NO_COLOR` | unset | set to disable colour output |

## The other tree

`apt-scripts` builds the same packages with dpkg and apt, from the same manifest
tables. Every PKGBUILD here has a `build.sh` there, and every generated port is
made from the same row.

| | `blfs-scripts` | `apt-scripts` |
|---|---|---|
| recipe | `PKGBUILD` | `build.sh` + `DEBIAN/control` |
| package | `.pkg.tar.zst` | `.deb` |
| repository | `/srv/pacman/repos/lfs` | `/srv/apt/repo` |
| install | `pacman -S` | `apt-get install` |
| groups | 9 | 10 (the same 9, plus `pm`) |
| recipes | 27 PKGBUILDs + 293 generated | 29 build.sh + 293 generated |
| 32-bit files | `/usr/lib32` | `/usr/lib32` |

Both use the same paths for 32-bit libraries, so a package built by one tree can
be installed on a system built by the other. Do not mix the two package
managers on one system: they do not know about each other's files.

See [`docs/apt-book`](../../apt-book/README.md) for the full book.
