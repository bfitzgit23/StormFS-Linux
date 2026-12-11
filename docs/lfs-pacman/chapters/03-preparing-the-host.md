# Chapter 3: Preparing the Host System

## Why the host matters

Every package of this book is built by the tools of the host. A host tool that
is older than the book expects, or one that is missing, makes stage 1 stop in
the middle of a package with an error that names no package.

The driver itself needs only a POSIX shell, `wget`, `tar`, `md5sum`, `chroot`,
`mountpoint` and `nproc` next to the usual core utilities. `curl` works too,
but it is only the fallback. The book needs more, and you can check it before
you spend an hour on a build.

## Host tools

The LFS book lists these. Each must exist and be able to do its own job:

| Tool | Used for | Check |
|---|---|---|
| `bash`, `sh` | every step script | `sh -c 'echo ok'` |
| `binutils` | the linker, and chapter 5 | `ld --version` |
| `bison`, `gawk`, `m4` | parsers the kernel and glibc need | `bison --version` |
| `bzip2`, `gzip`, `xz` | unpacking sources | `xz --version` |
| `coreutils`, `diffutils`, `findutils`, `grep`, `sed` | the build itself | `grep --version` |
| `gcc`, `g++` | the only compiler in stage 1 | `gcc -v` |
| `make`, `patch` | every package | `make --version` |
| `perl`, `python3` | `autoconf`, `meson`, `pip` | `python3 --version` |
| `tar` | unpack and later archive | `tar --version` |
| `texinfo` (`makeinfo`) | `bash`, `gcc`, `binutils` docs | `makeinfo --version` |
| `wget` | `./bootstrap.sh sources` | `wget --version` |
| `mountpoint`, `mount` | stage 2 mounts | `mountpoint --version` |
| `chroot` | stages 2, 3 and the kernel | `chroot --version` |

The driver requires the host to be 64-bit with a working compiler. A 32-bit
host can build a 32-bit system with this book, but every recipe here is
written for `x86_64`.

A short check for the ones that are easy to forget:

```sh
$ for t in bison gawk m4 makeinfo python3 wget; do
    command -v "$t" >/dev/null || echo "missing: $t"
  done
```

If something is missing, install it with the host's package manager now, not
in the middle of stage 1.

## The partition

The system needs its own partition or file. 30 GB is comfortable:

* the toolchain and the temporary tools take about 2 GB,
* the sources take about 5 GB,
* the finished base system takes about 3 GB,
* the rebuild of stage 3 keeps two copies of anything it replaces.

`lfs-scripts/disk.sh` does the partition, the filesystem and the mount in one
step. It is the `disk` stage of the driver:

```sh
$ sudo ./bootstrap.sh disk /dev/sdX --dry-run   # print the plan, write nothing
$ sudo ./bootstrap.sh disk /dev/sdX
```

> **The stage erases the whole disk.** It refuses to start when anything on the
> disk is mounted, and it asks you to type the device path again before it
> writes. Read the plan first. There is no undo.

By default it writes a **GPT** table with two partitions: a 512 MiB EFI
partition (FAT32, `/dev/sdX1`) and the rest as ext4 root (`/dev/sdX2`). The
root is mounted at `$LFS`, the EFI partition at `$LFS/boot/efi`, and the script
prints the two UUIDs to keep for `/etc/fstab` in [Chapter 11](11-system-configuration.md).

For a machine that boots from BIOS, ask for one MBR root partition instead:

```sh
$ sudo ./bootstrap.sh disk /dev/sdX --bios
```

The other options are `--esp-size 256M` to change the EFI partition and
`--yes` to skip the confirmation in a scripted run. `sudo ./bootstrap.sh
umount` removes both mounts when the build is finished.

Doing it by hand is the same work, and the book's way:

```sh
# sgdisk --zap-all /dev/sdX
# sgdisk --new=1:0:+512M --typecode=1:ef00 --new=2:0:0 --typecode=2:8300 /dev/sdX
# mkfs.vfat -F32 /dev/sdX1
# mkfs.ext4 -F -L lfs /dev/sdX2
```

`ext4` is the safe choice, and the only one `disk.sh` writes. `btrfs` and `xfs`
work too if you make them yourself. The kernel built later must have the driver
for whichever you pick, or the system will not boot.

## Set the variable and mount

Every shell that touches the build needs `LFS`. Put it in your profile or
export it each time. `disk.sh` mounts the filesystems for you; the commands
below are what it runs:

```sh
$ export LFS=/mnt/lfs
$ sudo mkdir -pv $LFS
$ sudo mount -v /dev/sdX2 $LFS
$ sudo mkdir -pv $LFS/boot/efi
$ sudo mount -v /dev/sdX1 $LFS/boot/efi     # GPT layout only
```

If you use a swap partition, enable it before the build. The compiler is the
heaviest program you will run, and a machine that starts swapping will take
much longer than the table in [Chapter 2](02-how-to-build.md) says.

The driver also mounts these under `$LFS` during stage 2, and unmounts them
when it is done:

```sh
# mount -v --bind /dev  $LFS/dev
# mount -vt proc  proc  $LFS/proc
# mount -vt sysfs sysfs $LFS/sys
# mount -vt tmpfs tmpfs $LFS/run
```

Do not mount them by hand unless you are running a step yourself; the driver
checks with `mountpoint -q` first, so a manual mount is not an error.

## The umask

The build writes files that later belong to the system. A permissive umask
lets group or other write them, and some packages then refuse to install or
behave oddly. Both the book and the driver use `umask 022`:

```sh
$ umask 022
```

`bootstrap.sh` sets it for itself. Your own steps should run with the same
value.

## The sources directory

`$LFS/sources` holds the tarballs and the unpacked trees during stages 1 and 2,
and the driver removes neither. Keep 5 GB free there:

```sh
$ mkdir -pv $LFS/sources
$ chmod -v a+wt $LFS/sources
```

The sticky bit on the directory means a user cannot delete another user's
files there, which matters in stage 1 when a step runs as you and another
runs as `root` later.

One directory holds a trap: stage 2 copies `steps/`, `pkgs/` and `files/` into
`$LFS/sources/lfs-scripts/`. If you edit a step script in `$LFS/sources/...`,
the next stage 2 overwrites it from the host tree. Edit in `lfs-scripts/` on
the host, not in the copy.

## When the host is wrong

Three problems are common enough to name:

* **`gcc` was built without a C++ front end.** `g++` exists but cannot compile
  a hello-world. Stage 1 fails in `gcc-pass1`. Install the C++ package.
* **`makeinfo` is missing.** `bash` and `gcc` build without documentation and
  then fail on an install rule that expects it. Install `texinfo`.
* **The host is a distribution that ships `python3` without `ensurepip`.** The
  `wheel`, `setuptools` and `pip` steps of chapter 7 need it. The steps are
  written to install each module from source, so this usually works, but
  check the log if `pip` fails.

The next chapter downloads the sources. Nothing is compiled yet, so a mistake
here costs minutes, not hours.
