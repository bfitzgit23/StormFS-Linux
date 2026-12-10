# Chapter 12: Making the System Bootable

The system has packages, a configuration and a shell. It does not have a kernel
of its own or a bootloader, so it cannot start without the host it was built on.
This chapter fixes both, following book chapters 10.3 and 10.4.

## The kernel

The kernel is the one package this tree builds outside the package manager.
`bootstrap.sh kernel` unpacks the tarball, runs three `make` commands in the
chroot and copies the result to `/boot`:

```sh
sudo ./bootstrap.sh kernel
```

What it runs, in full:

```sh
cd /sources/linux-7.3.8
make defconfig
make
make modules_install
cp -v arch/x86/boot/bzImage /boot/vmlinuz-7.3.8
cp -v System.map /boot/System.map-7.3.8
cp -v .config /boot/config-7.3.8
```

`defconfig` writes a configuration that runs on most x86_64 machines. It is a
starting point, not a tuned kernel: it has no driver for a specific Wi-Fi card
and no support for a filesystem outside the common set. Change the
configuration before `make` if the machine needs more:

```sh
sudo chroot "$LFS" /usr/bin/env -i HOME=/root TERM=dumb \
        PATH=/usr/bin:/usr/sbin /bin/sh -c \
        "cd /sources/linux-7.3.8 && make menuconfig"
```

Keep the resulting `.config`. It is copied to `/boot/config-<version>`, and it
is what you compare against after an upgrade.

### Choosing a version

`KERNEL` selects the version, and the default is 7.3.8:

```sh
sudo KERNEL=7.4 ./bootstrap.sh kernel
```

Two rules apply, and the driver implements both:

* kernel.org never names the first release of a series `X.Y.0`, so `7.4.0` is
  shortened to `7.4` and downloads the same tarball;
* a release candidate comes from the `testing` directory of the same series, so
  `KERNEL=7.4-rc6` downloads `v7.x/testing/linux-7.4-rc6.tar.xz`.

The tarball goes into `$LFS/sources` and is reused on the next run.

## The initramfs

A kernel with the root filesystem driver built in can mount `/` directly. A
root on LVM, LUKS or Btrfs usually cannot, so an initramfs mounts it first and
then hands over.

The base system has no initramfs generator: `dracut` arrives with the
`kernel` group of `../blfs-pacman`. When dracut is installed,
`/usr/lib/stormfs/initramfs.sh` exists, and `bootstrap.sh kernel` calls it
automatically:

```sh
if [ -x "$LFS/usr/lib/stormfs/initramfs.sh" ]; then
        chroot "$LFS" /usr/bin/env -i ... /usr/lib/stormfs/initramfs.sh
fi
```

After the BLFS layer, rebuild it by hand when the kernel changes:

```sh
sudo ./blfs-scripts/blfs.sh initramfs
```

Without an initramfs, GRUB boots with two lines: `linux` and, when the file
exists, `initrd`. With one, the `initrd` line is required.

## GRUB

`grub` is a chapter 8 package, so `/usr/sbin/grub-install` and
`/usr/sbin/grub-mkconfig` are already installed. Install the bootloader from
the chroot, with the target disk mounted:

```sh
sudo chroot "$LFS" /usr/bin/env -i HOME=/root TERM=dumb \
        PATH=/usr/bin:/usr/sbin /bin/bash --login
```

### BIOS

```sh
grub-install --target=i386-pc /dev/sda
```

The first disk, not a partition. GRUB writes its boot image into the space
before the first partition.

### UEFI

The EFI system partition must be mounted at `/boot/efi` and formatted with a
FAT filesystem:

```sh
mount --types vfat /dev/sda1 /boot/efi
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=STORMFS
```

`--bootloader-id` names the directory GRUB writes under
`/boot/efi/EFI/`; the firmware menu shows it.

### The configuration

```sh
grub-mkconfig -o /boot/grub/grub.cfg
```

`grub-mkconfig` finds the kernels in `/boot` and writes one menu entry per
kernel. The result looks like this, with the initrd line only when an initramfs
was built:

```text
menuentry "StormFS Linux, kernel 7.3.8" {
        linux /boot/vmlinuz-7.3.8 root=/dev/sda2 ro
        initrd /boot/initramfs-7.3.8.img
}
```

Check the file before you reboot. A wrong `root=` value is the most common
reason a new system stops at `Kernel panic - not syncing: VFS: Unable to mount
root fs`.

## The first boot

```sh
exit            # leave the chroot
sudo umount "$LFS"/{dev,proc,sys,run}
sudo umount "$LFS"
sudo reboot
```

Remove the install medium from the firmware's boot order, or select the disk
by hand. A successful boot ends at a login prompt on `tty1`; log in as `root`.

If it stops, the message on the screen names the step:

| Message | Cause |
|---|---|
| `Kernel panic ... Unable to mount root fs` | the `root=` value in `grub.cfg`, or a missing filesystem driver in the kernel |
| `INIT: cannot execute /sbin/init` | the sysvinit package did not install, or `/sbin/init` is not a symlink to it |
| `Kernel panic ... no init found` | the initramfs is missing or is not the one the kernel was built for |
| a stream of `mount: ... failed` | `/etc/fstab` names a device that does not exist |

Each of these is fixed from the host, with the target still at `$LFS` and the
chroot available.

## After the first boot

The system is now self-hosting: it can build its own packages with `mkpkg`, and
`pacman -Q` lists everything it installed. Two things are still missing, and
both come from `../blfs-pacman`:

* the firmware blobs the hardware needs, from `linux-firmware`;
* a display manager and a desktop, if the machine should boot to a graphical
  login.

The kernel and GRUB from this chapter are enough to run the console system and
to build those packages on it.

> **Status:** `bootstrap.sh kernel` and the GRUB commands follow the book. No
> kernel was built and no machine was booted from this tree on the host that
> wrote this book, so the exact `defconfig` options and the `grub.cfg` content
> are unverified.
