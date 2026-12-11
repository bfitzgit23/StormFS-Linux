# Chapter 2: How to Build an LFS System

## One driver, ten stages

Everything in this book is run by one script:

```sh
$ ./bootstrap.sh
usage: ./bootstrap.sh <stage>

  host [--install]  check (and install) the host build tools
  disk <dev> [--bios] [--dry-run] [--yes]
            partition and format a disk, then mount it at $LFS (ERASES it)
  umount    unmount $LFS/boot/efi and $LFS
  sources   download and verify every package of the book
  1         build the temporary toolchain      (regular user)
  2         build the base system with pacman  (root)
  3         rebuild the base system            (root)
  4 [file]  compress the base system
  kernel    build Linux 7.3.8                 (root)
  iso [f]   build the hybrid BIOS/UEFI ISO    (root; uses blfs-scripts/iso/mkiso.sh)

Environment: LFS (default /mnt/lfs), KERNEL (default 7.3.8)
```

The first three stages prepare the machine: `host` finds or installs the build
tools, `disk` writes the partition table, the filesystems and the mounts, and
`umount` takes the mounts away again when the build is done.

| Stage | Runs as | Writes to | Time (fast machine) | Disk |
|---|---|---|---|---|
| `host` | you | the host's package database | 1-5 min | none |
| `disk` | root | the disk's partition table, `$LFS` | 1-2 min | the whole disk |
| `umount` | root | nothing | seconds | none |
| `sources` | you | `$LFS/sources` | 10-40 min, network bound | 5 GB |
| `1` | you, **not root** | `$LFS/tools`, `$LFS/sources` | 2-4 h | 2 GB |
| `2` | root | `$LFS` | 3-6 h | 8 GB |
| `3` | root | `$LFS` | 2-4 h | 2 GB, on top of stage 2 |
| `4` | you | a `.tar.xz` file | 20-60 min | size of the system |
| `kernel` | root | `$LFS/boot` | 10-40 min | 1 GB while building |
| `iso` | root | the ISO file | 10-20 min | 3 GB |

Stage 2 is the long one because pacman builds every package of chapter 8 from
source, twice if you also run stage 3.

## Stages 1 and 2, in order

**`sources`** reads `files/sources.list`, downloads each file into
`$LFS/sources`, and checks its md5. A file that is already there is skipped, so
running it again after a network drop costs nothing. The kernel tarball is
downloaded too, because it is not in `sources.list`.

**`1`** builds the cross toolchain and the temporary tools, `chapter05` and
then `chapter06`. It creates `$LFS/tools` and runs each step script inside the
unpacked source directory. It refuses to run as root: the tools must be built
by your own user so they are known to be sane.

**`2`** does five things in order:

1. mounts `/dev`, `/proc`, `/sys` and a tmpfs on `/run` under `$LFS`,
2. copies `steps/`, `pkgs/` and `files/` into `$LFS/sources/lfs-scripts/` and
   installs `mkpkg` as `$LFS/usr/bin/mkpkg`,
3. runs the chapter 7 filesystem steps: `changingowner`, `kernfs`,
   `creatingdirs`, `createfiles`,
4. enters the chroot and runs the rest of chapter 7, installing `pacman` and
   the temporary tools,
5. installs every package of `steps/chapter08.order` and then
   `steps/chapter09.order` with `mkpkg`, and unmounts the target.

**`3`** rebuilds `steps/chapter08.order` with the system's own toolchain. The
book does this too. It is optional, but the first pass used the temporary
compiler, and a second pass with the real one removes the difference.

**`4`** writes an archive of the finished system. It skips `sources`, `tools`,
`tmp`, `dev`, `sys`, `proc` and `run`, because those are host state or build
leftovers:

```sh
$ ./bootstrap.sh 4 lfs-rootfs.tar.xz
```

The archive is what you keep. A later mistake in stage 2 or 3 does not need a
rebuild if you have one.

## The kernel stage

The kernel is not part of chapter 8. Stage `kernel` unpacks the tarball into
`$LFS/sources`, enters the chroot and runs:

```sh
cp /sources/lfs-scripts/files/kernel-config-x86_64 .config
make olddefconfig
make
make modules_install
cp -v arch/x86/boot/bzImage /boot/vmlinuz-<version>
cp -v System.map /boot/System.map-<version>
cp -v .config /boot/config-<version>
```

The config is the generic one in `lfs-scripts/files/kernel-config-x86_64`, not
`make defconfig`. It has broad hardware coverage and no distribution naming
(`CONFIG_LOCALVERSION` is empty, no `CONFIG_GENTOO_*` symbols). `olddefconfig`
adapts it to the version `KERNEL=` selects. If a driver you need is missing,
run `make menuconfig` in the tree and keep that `.config`; the stage only
copies the seed file when `.config` does not exist yet.

`KERNEL=` picks another version:

```sh
# KERNEL=7.4.0 sudo -E ./bootstrap.sh kernel
```

A first release of a series is named `7.4`, never `7.4.0`, so the driver
shortens `7.4.0` to `7.4`. `KERNEL=7.4-rc6` downloads from `v7.x/testing/`.

If dracut is already installed in the target, the kernel stage also runs
`/usr/lib/stormfs/initramfs.sh`. A bare base system has no dracut, so it is
skipped there; the BLFS book adds it.

## Resume

`lfs-scripts` has **no state file**. Stage 2 runs from its first step every
time, and a second stage 2 rebuilds packages that are already installed.

That is fine for `pacman`, which sees an installed package and reinstalls it,
but it wastes hours. When a step fails, fix it and run the rest by hand:

```sh
# chroot /mnt/lfs /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin \
    /bin/sh -e -c 'mkpkg /sources/lfs-scripts/pkgs/<name>'
```

Then run the driver with the same stage when you want the whole list again.
`blfs-scripts` (the next book) does keep a state file, so from that point on a
failed step is skipped on the next run.

## The ISO stage

```sh
# ./bootstrap.sh iso stormfs.iso
```

That calls `../blfs-scripts/iso/mkiso.sh --rootfs "$LFS" --output stormfs.iso`.
It needs `xorriso`, `mksquashfs`, `grub-mkimage` and `mtools` on the host.
`blfs-scripts/blfs.sh host --install` installs them, and the ISO build records
its own steps, so a second run continues where the first stopped.

## Before you start

1. Read [Chapter 3](03-preparing-the-host.md) and check the host tools. A
   missing `bison` or `gawk` stops stage 1 an hour in.
2. Mount the target and `export LFS=/mnt/lfs` in every shell you use.
3. Run `sources` first. It is the only stage that can be repeated with no cost.
4. Keep the log of stage 1 and stage 2. `mkpkg` prints one line per package,
   and the first failing package is the one to fix.
