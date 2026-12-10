# Chapter 10: The Live ISO

## The ISO builder is shared

The apt tree does not have its own ISO script. It calls the one in
`../blfs-scripts/iso/mkiso.sh`, because an ISO is a file layout, not a package
format:

```sh
sudo ./apt.sh iso iso/stormfs-apt-$(date +%Y%m%d).iso
```

The script:

1. copies the target root filesystem to `work/iso/live/rootfs`,
2. compresses it to `boot/rootfs.sfs` (or `LiveOS/squashfs.img` with dracut),
3. builds the live initramfs,
4. puts GRUB's `bootx64.efi` in an 8 MiB FAT `efiboot.img`,
5. copies syslinux 6.03 for BIOS,
6. writes one hybrid image with `xorriso`, volume label `STORMFS`.

The state lives under `work/iso/.state`, so a failed `mksquashfs` resumes with
the same command.

## What a live apt system needs

The ISO boots the target as it is. On this tree that means:

* the kernel, from the base build, and the initramfs `dracut` writes in the
  `kernel` group,
* `rc.local` from `iso/files/`, which starts X as the live user,
* a session to start: `startxfce4` from `.xinitrc`, or LightDM with
  `lightdm-gtk-greeter`,
* `rootfs.squashfs` at `/run/stormfs/`, published by the live `rc.local`.

`./apt.sh all` builds the `kernel` and `installer` groups before the ISO, so the
firmware, the initramfs, Calamares and the StormFS preset (`/etc/calamares`) are
all in the image.

## Test it

```sh
./iso-builder/run_qemu iso/stormfs-apt-$(date +%Y%m%d).iso
```

Boot both firmware types. QEMU defaults to BIOS; use a UEFI machine type for
the EFI path.

What to check:

1. the boot menu appears (GRUB for UEFI, syslinux for BIOS),
2. the kernel and live initramfs load,
3. the live system reaches the desktop,
4. `/run/stormfs/rootfs.squashfs` exists.

Step 4 is the one a changed volume label breaks. The live `rc.local` finds the
boot medium by that label; change the label and the image boots to a shell.

## Host tools

```sh
./apt.sh host --iso --install
```

`xorriso`, `mksquashfs`, `grub-mkimage`, `grub-mkrescue`, `mtools`,
`mkfs.vfat` and `dialog`. On the machine that wrote this book none of them was
installed, so the ISO was never built here.

## Size

The compressed root filesystem dominates. An apt XFCE system with the SLFS set
compresses to about 1.5-2.5 GB. Without browsers and office it is smaller than
the pacman tree's image, because it has fewer packages.

## Install to a disk

```sh
sudo ./apt.sh installer
```

That builds `pkgs/calamares/build.sh` and then runs
`../blfs-scripts/calamares/install-preset.sh "$LFS"`, which copies the settings
and branding into `/etc/calamares`. The package carries the binaries and
modules; the preset carries the StormFS answers.

Calamares needs KDE Frameworks, kpmcore, yaml-cpp, boost, parted and polkit-qt,
and none of them is a table row in either tree. Install those from BLFS first,
or the build stops at the first missing `pkg-config` module.

Two other ways to reach a disk, if the installer is not what you want:

* boot the live image and copy the root filesystem to a partition by hand,
  then fix `fstab` and the bootloader,
* build the package in `../blfs-scripts` and install the `.deb` there.
