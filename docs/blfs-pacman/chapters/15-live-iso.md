# Chapter 15: The Live ISO

## One command

```sh
# ./blfs.sh iso iso/stormfs-$(date +%Y%m%d).iso
```

The driver passes the finished system to the ISO builder:

```sh
sh blfs-scripts/iso/mkiso.sh --rootfs /mnt/lfs --output iso/stormfs-20261210.iso
```

`mkiso.sh` takes a root filesystem, not a package list. It copies that tree,
compresses it, builds a live initramfs for its kernel, and writes one hybrid
image that boots on UEFI and on legacy BIOS. The volume label is `STORMFS`,
and the source rootfs is never modified: the copy is made with `tar`, not a
bind mount.

## The steps

Each step is recorded in `work/iso/.state` and logged in
`work/iso/logs/<step>.log`. A failed or interrupted run continues from the
first unfinished step when you run the same command again.

| Step | What it does |
|---|---|
| `check` | host tools, kernel, module tree, grub modules |
| `prepare` | clean `work/iso/live` and create the directory skeleton |
| `overlay` | copy the rootfs into the work tree |
| `squashfs` | compress the copy |
| `initramfs` | build the live initramfs from the target's own kernel |
| `efi` | GRUB EFI image, then an 8 MiB FAT `efiboot.img` |
| `syslinux` | the isolinux files for legacy BIOS |
| `iso` | one `xorriso` hybrid image |

### check

The step refuses to run on a tree that is not a finished system (`$ROOTFS/usr`
missing), on a rootfs with something still mounted below it, and on a system
with no kernel modules. It then finds:

```text
kernel  : /mnt/lfs/boot/vmlinuz-7.3.8  (7.3.8)
grub    : /mnt/lfs/usr/lib/grub/x86_64-efi
distro  : StormFS Linux              (from os-release)
mode    : dracut                     (dracut in the rootfs) or vendor
```

The mode decides two later steps: where the squashfs goes, and which initramfs
is built. It is written to `work/iso/.mode` so the decision stays fixed even if
you change the rootfs between runs.

Host tools it needs: `xorriso`, `mksquashfs`, `mkfs.vfat`, `mcopy`, `mmd`,
`grub-mkimage` and `tar`. When one is missing, the step prints the install
command for your distribution (it uses `blfs-scripts/lib/deps.sh`) and stops.

### overlay

The rootfs is copied with exclusions, so the image does not carry the build
leftovers:

```text
proc sys dev run tmp sources build var/cache var/tmp var/log home swapfile
```

`/etc/stormfs-live` is written into the copy, so software can tell a live
session from an installed system. `iso/files/live-rc.local` replaces
`/etc/rc.d/rc.local` in the copy only.

### squashfs

```sh
mksquashfs "$LIVE/rootfs" "$SQ" -b 1048576 -comp xz -noappend
```

1 MiB blocks, xz compression, one image. The path depends on the mode:

| Mode | Squashfs path on the medium |
|---|---|
| `dracut` | `LiveOS/squashfs.img` |
| `vendor` | `boot/rootfs.sfs` |

The step reads the file back to check for the `hsqs` magic before it continues.
A squashfs that `mksquashfs` wrote but cannot be read is the one failure that
would only show up at boot.

### initramfs

With dracut in the rootfs, the live initrd is built *from the target's own
kernel*, inside a chroot:

```sh
dracut --force --no-hostonly --add 'dmsquash-live' \
	--add-drivers 'overlay squashfs loop cdrom sr_mod' \
	/tmp/stormfs-initrd 7.3.8
```

and the boot arguments become:

```text
root=live:CDLABEL=STORMFS rd.live.image rd.live.overlay.overlayfs=1 quiet
```

The overlay argument gives the live system a writable layer in RAM, so the
medium itself stays read-only. The menu also gets a `rd.shell rd.debug
verbose` variant and two `rd.live.ram=1` variants that copy the image to RAM
and free the drive.

Without dracut the builder falls back to the venom `mkinitramfs` script, which
it downloads, runs in the chroot and removes afterwards. The boot arguments in
that mode are just `quiet` or `verbose`, and `ram` for the RAM variant.

### efi

`grub-mkimage` writes `bootx64.efi` with an early config that finds the ISO by
its `/boot/vmlinuz` file, then loads `/boot/grub/grub.cfg`. The module list
covers `iso9660`, `search_fs_file`, GPT and MBR partitions and the video
modules the menu uses.

The EFI image lives in an 8 MiB FAT file, `boot/efiboot.img`, with `mcopy`
when mtools is installed and a loop mount otherwise:

```sh
mkfs.vfat -n STORM-UEFI efiboot.img
mmd -i efiboot.img ::/EFI ::/EFI/BOOT
mcopy -i efiboot.img bootx64.efi ::/EFI/BOOT/bootx64.efi
```

### syslinux

syslinux 6.03 is downloaded from `mirrors.edge.kernel.org` and the BIOS files
are copied into `isolinux/`: `isolinux.bin`, `ldlinux.c32`, `libutil.c32`,
`libcom32.c32`, `vesamenu.c32`, `menu.c32`, `chain.c32`, `reboot.c32` and
`poweroff.c32`. The same archive supplies `isohdpfx.bin`, the MBR code the
hybrid image needs to boot from a USB stick.

### iso

```sh
xorriso -as mkisofs \
	-iso-level 3 -full-iso9660-filenames -J -joliet-long -r \
	-volid STORMFS \
	-isohybrid-mbr isohdpfx.bin \
	-c isolinux/boot.cat \
	-b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table \
	-eltorito-alt-boot \
	-e boot/efiboot.img -no-emul-boot -isohybrid-gpt-basdat \
	-o stormfs.iso live
```

One file, two boot records: El Torito BIOS from `isolinux.bin`, El Torito UEFI
from `efiboot.img`, and a GPT layout so `dd` to a USB stick works.

## How the live system finds the installer's files

The GRUB menu has four entries (`normal`, `debug`, copy to RAM, copy to RAM
with debug), plus "Boot the first hard disk", "Reboot" and "Power off".
`@DISTRONAME@` and the kernel arguments are filled in by `mkiso.sh` from
`os-release` and the initramfs mode.

Late in the boot, the LFS bootscripts run `/etc/rc.d/rc.local`, which in the
live copy is `iso/files/live-rc.local`. It finds the medium by volume label
(`blkid -L STORMFS`, then `/dev/sr0`, `/dev/cdrom`, `/dev/sd*`) and links the
compressed root filesystem to a fixed path:

```text
/run/stormfs/rootfs.squashfs
```

That is the path Calamares `unpackfs` reads (chapter 14). It also checks the
places a live init may already have mounted the medium
(`/run/initramfs/live`, `/run/live`, `/run/media/live`, `/live`), so it does
not mount it twice.

If the link is missing on the live system, the label is wrong or the squashfs
is at a path the script does not know:

```sh
# blkid /dev/sr0
# ls -l /run/stormfs/
```

## Testing the image

```sh
$ ./iso-builder/run_qemu iso/stormfs-20261210.iso
$ ./iso-builder/run_qemu iso/stormfs-20261210.iso --uefi
$ ./iso-builder/run_qemu iso/stormfs-20261210.iso --ram
```

The script boots with 4 GB of RAM and 2 CPUs, BIOS by default, and switches to
UEFI with `--uefi`. `--ram` adds the copy-to-RAM kernel arguments. What to
check, in order:

1. the menu appears (GRUB for UEFI, syslinux for BIOS),
2. the kernel and the live initrd load,
3. the live system reaches the desktop,
4. `/run/stormfs/rootfs.squashfs` exists,
5. `calamares` starts and its first page shows the StormFS branding.

Step 4 is the one a changed label breaks. Step 5 is the one a wrong preset
breaks.

## Disk and time

The compressed root filesystem dominates the image. A full desktop with the
extras set is a few GB of ISO; the work tree needs roughly twice the rootfs
free while `mksquashfs` runs. The xz compression step is also the slow one: on
a laptop expect tens of minutes, on many cores much less.

Keep the work tree if you want to rebuild only the last steps:

```sh
# ./blfs-scripts/iso/mkiso.sh --rootfs /mnt/lfs --output iso/stormfs.iso --work work/iso
```

`--no-resume` throws the state away and starts from `prepare`.

> **Not verified:** no ISO was built here. This machine has no `xorriso`,
> `mksquashfs`, `grub-mkimage` or `mtools`, so the steps above are the script's
> own plan, not a run. The image size and the compression time are estimates.
