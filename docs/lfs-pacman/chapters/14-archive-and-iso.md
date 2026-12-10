# Chapter 14: Archiving the Base and Building the ISO

A finished base system is a directory tree at `$LFS`. Two stages turn it into
something you can keep or hand to someone else:

* `bootstrap.sh 4 file.tar.xz` writes a compressed archive of the tree;
* `bootstrap.sh iso file.iso` packs the same tree into a bootable hybrid image.

Neither stage installs anything, and both are safe to re-run.

## The archive

```sh
./bootstrap.sh 4 lfs-rootfs.tar.xz
```

The stage changes into `$LFS` and writes one `tar` stream:

```sh
cd "$LFS" && XZ_DEFAULTS='-T0' tar \
        --exclude='./sources' \
        --exclude='./tools' \
        --exclude='./tmp/*' \
        --exclude='./dev/*' \
        --exclude='./sys/*' \
        --exclude='./proc/*' \
        --exclude='./run/*' \
        -cvJpf "$out" .
```

Each exclusion has a reason:

| Excluded | Why |
|---|---|
| `./sources` | the tarballs and build trees; hours to compress and easy to download again |
| `./tools` | the temporary toolchain; the finished system does not use it |
| `./tmp`, `./dev`, `./sys`, `./proc`, `./run` | mount points and scratch space, not part of the system |

`XZ_DEFAULTS='-T0'` lets `xz` use every core. On a large tree that is the
difference between a few minutes and an hour.

Restore it on a fresh partition with:

```sh
sudo tar -xJpf lfs-rootfs.tar.xz -C /mnt/lfs
```

Then set `/etc/fstab`, install GRUB and the kernel as in chapters 11 and 12.
The archive has no bootloader: GRUB writes to a disk, and a disk is not a tar
file.

## The ISO

```sh
sudo ./bootstrap.sh iso stormfs-$(date +%Y%m%d).iso
```

The stage runs `../blfs-scripts/iso/mkiso.sh` with `$LFS` as the root
filesystem and the file you named as the output. Without a name it writes its
default under `blfs-scripts/iso/`.

`mkiso.sh` is one file with eight recorded steps:

| Step | What it does |
|---|---|
| `check` | looks for the host tools and the kernel in the rootfs |
| `prepare` | cleans the work tree |
| `overlay` | copies the rootfs into `work/iso/live/rootfs`; the source is never changed |
| `squashfs` | compresses the copy to `boot/rootfs.sfs` |
| `initramfs` | builds the live initramfs (dracut when present, the internal builder otherwise) |
| `efi` | builds a GRUB `bootx64.efi` inside an 8 MiB FAT `efiboot.img` |
| `syslinux` | copies the syslinux 6.03 files for legacy BIOS |
| `iso` | writes one hybrid image with `xorriso`, volume label `STORMFS` |

The image boots both ways: UEFI uses the FAT EFI image, BIOS uses syslinux.
Both boot the same squashfs. The live system finds the medium by its volume
label, mounts the squashfs, and runs the `rc.local` that `iso/files/` installs.

### Host tools

`mkiso.sh` needs four tools that a desktop distribution may not have:

```sh
xorriso        # writes the image
mksquashfs     # compresses the root filesystem
grub-mkimage   # builds the EFI image
mtools         # writes FAT without mounting it
```

`../blfs-scripts/blfs.sh host --iso --install` finds the right package names
for the host distribution and installs them. On this tree the ISO step never
runs inside the target: it is a host job, because it reads the target and
writes a file next to it.

### Resume

Every step is recorded in `work/iso/.state` with a log in
`work/iso/logs/<step>.log`. A build that stops at `squashfs` (out of disk, a
cancelled `sudo`) resumes with the same command and skips `overlay`.

### Size

The squashfs dominates the image. A base system with the package manager and
its repository compresses to a few hundred megabytes; the desktop tree from
`../blfs-pacman` reaches 1.5 to 2.5 GB.

## Which one to use

* An **archive** is for keeping a known-good base, for copying it to another
  disk, or for a CI job that needs the same starting point twice.
* An **ISO** is for installing on a machine you do not want to build on, or for
  showing the system to someone.

The archive keeps ownership, permissions and symlinks exactly. The ISO does
too, inside the squashfs, but the running live system is read-only apart from
`/run` and `/tmp`, so it is not a place to work.

## Check the archive

```sh
tar -tJf lfs-rootfs.tar.xz | head
tar -tJf lfs-rootfs.tar.xz | grep -c '^\./usr/bin/'
```

The first command lists the top of the tree, the second counts the binaries.
A file with zero binaries is a failed archive: check that `$LFS` was mounted
when the stage ran.

> **Status:** the archive command is the one in `bootstrap.sh`; no archive was
> written here. `mkiso.sh` was never run on this machine, which has none of the
> four host tools.
