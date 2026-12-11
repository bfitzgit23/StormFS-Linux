# Chapter 17: Package Reference

This chapter is the index: what the tree contains, how many pieces there are,
where the version numbers come from and which book covers what comes next.

## What the tree contains

| Path | Files | Contents |
|---|---|---|
| `bootstrap.sh` | 1 | the driver: sources, stages 1 to 4, kernel, ISO |
| `steps/` | 5 order files, 5 + 17 + 40 scripts | the book's commands for chapters 5, 6 and 7 |
| `pkgs/` | 121 directories | one PKGBUILD per package of chapters 5 to 9 |
| `files/` | 5 | `fetch`, `mkpkg`, `makepkg.conf`, `pacman.conf`, `sources.list` |

The order files hold the build order, one name per line:

| File | Entries | Covers |
|---|---|---|
| `steps/chapter05.order` | 5 | binutils, gcc pass 1, Linux headers, glibc, libstdc++ |
| `steps/chapter06.order` | 17 | the cross-compiled temporary tools |
| `steps/chapter07.order` | 36 | the chroot and the temporary tools inside it |
| `steps/chapter08.order` | 120 | the basic system software |
| `steps/chapter09.order` | 2 | `udev`, `lfs-bootscripts` |

`steps/chapter07/` holds 40 scripts while its order file names 36 packages: the
book has a few plain command sequences that are not a package (ownership,
kernel filesystems, the directory layout, the initial device nodes). The
driver runs those four directly and builds the rest.

`files/sources.list` has 139 checked entries, one per source or patch, in three
columns: md5, file name, URL.

## Where the versions come from

Two answers apply, and they are different on purpose.

* **The recipes are the book's.** The PKGBUILDs, their URLs and their patches
  come from the book this tree follows.
* **The versions are the current LFS development book's** (r13.1-42), not the
  March 2025 copy of the pacman book. Only the version, URL and checksum values
  were replaced; the commands are the book's.

The kernel is a special case. It is 7.3.8 because 7.4.0 does not exist:
`linux-7.4.0.tar.xz` returns 404, and the newest stable tarball under
`v7.x/` is `linux-7.3.8.tar.xz`. `KERNEL=` overrides it, and a first release is
named `7.4`, never `7.4.0`.

## A selection of packages

Versions read from the PKGBUILDs in this tree:

| Package | Version | Role |
|---|---|---|
| binutils | 2.47 | assembler, linker, `ar`, `ranlib` |
| gcc | 16.2.0 | the C and C++ compiler |
| glibc | 2.44 | the C library and the dynamic loader |
| make | 4.4.1 | the build tool every recipe calls |
| bash | 5.3 | the shell the recipes run in |
| coreutils | 9.12 | `ls`, `cp`, `install`, and the rest |
| util-linux | 2.42.4 | `mount`, `blkid`, `fdisk`, `login` |
| shadow | 4.20.4 | `useradd`, `passwd`, `groupadd` |
| linux-pam | 1.5.2 | the authentication stack |
| python | 3.15.2 | the interpreter meson and several recipes need |
| udev | 262.2 | the device manager, built from systemd's source with logind off |
| sysvinit | 3.14 | `/sbin/init`, `shutdown`, `reboot`, `telinit` |
| lfs-bootscripts | 20250827 | `/etc/rc.d/init.d/*` and the runlevel links |
| pacman | 7.0.0 | the package manager |
| pacman-contrib | 1.11.0 | `repo-add` and the helper tools |

To print every version in the tree:

```sh
for d in lfs-scripts/pkgs/*/; do
        n=$(basename "$d")
        v=$(grep -m1 '^pkgver=' "$d/PKGBUILD" | cut -d'"' -f2)
        printf '%-22s %s\n' "$n" "$v"
done | sort
```

Checksums are in `files/sources.list` (md5, the book's own format) and in each
PKGBUILD's `md5sums=()` array. The two must agree; `bootstrap.sh sources`
checks the list, and `makepkg` checks the array.

## Kernel and firmware

| Piece | Comes from | Installed by |
|---|---|---|
| the kernel | `bootstrap.sh kernel` | `tar` in `/sources`, then `make modules_install` |
| firmware blobs | `linux-firmware` in `../blfs-pacman` | that tree's `kernel` group |
| the initramfs | `dracut` in `../blfs-pacman` | `/usr/lib/stormfs/initramfs.sh` |

The kernel is the one thing the LFS half of the tree builds outside pacman, so
`pacman -Q` does not list it. Its files are `/boot/vmlinuz-<version>`,
`/boot/System.map-<version>` and `/boot/config-<version>`.

## What this book does not cover

| Topic | Where it is |
|---|---|
| Xorg, GTK3, the desktop | `../blfs-pacman` |
| the 32-bit libraries (only gcc's multilib is here) | `../blfs-pacman` |
| LightDM, XFCE, the applications | `../blfs-pacman` |
| Calamares and the install ISO | `../blfs-pacman` |
| the same packages as `.deb` files | `../apt-book` |

## Companion books

| Book | Covers |
|---|---|
| `../lfs-book` | the older base guide; it describes Emerald, pkgutils and OpenRC |
| `../blfs-pacman` | what comes after this base, in the same style |
| `../blfs-book` | the BLFS tree as it was first written |
| `../apt-book` | the same packages built as `.deb` files with dpkg and apt |

## Building the book

```sh
cd docs/lfs-pacman
make            # html/book.html and html/index.html
make chunks     # one HTML page per chapter
make wget-list  # 140 sources plus the kernel tarball
```

The `wget-list` target reads `files/sources.list` and adds
`linux-7.3.8.tar.xz` from kernel.org, because the driver downloads the kernel
itself instead of taking it from the list.

> **Status:** the counts and versions above were read from the tree with the
> commands shown. No package was built, so a version that does not compile
> against its own source is still possible.
