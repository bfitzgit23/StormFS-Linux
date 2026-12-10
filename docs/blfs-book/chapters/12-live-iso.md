# Chapter 12: The Live ISO

## One image, both firmwares

```sh
sudo ./blfs.sh iso iso/stormfs-$(date +%Y%m%d).iso
```

`iso/mkiso.sh` writes one hybrid image that boots on BIOS and on UEFI:

| Firmware | Bootloader | Files |
|---|---|---|
| UEFI | GRUB EFI | `efi/boot/bootx64.efi`, `boot/grub/grub.cfg` |
| BIOS | syslinux / isolinux | `isolinux/isolinux.bin`, `isolinux.cfg` |

The volume label is `STORMFS`. The live system uses it to find its own boot
medium, so do not change the label without changing the scripts.

## The steps

1. **Copy.** The target root filesystem is copied to `work/iso/live/rootfs`.
   The source is not touched.
2. **Compress.** The copy becomes `boot/rootfs.sfs` with `mksquashfs`, or
   `LiveOS/squashfs.img` when the system has dracut.
3. **Initramfs.** The live initramfs boots the compressed root.
4. **EFI.** GRUB's `bootx64.efi` goes into an 8 MiB FAT image,
   `efi/boot/efiboot.img`.
5. **BIOS.** syslinux 6.03 is copied with its `ldlinux.c32` and menu modules.
6. **Write.** `xorriso` writes one image with `-isohybrid-mbr` and
   `-isohybrid-gpt-basdat`.

Each step has its own state under `work/iso/.state`, so a failed `mksquashfs`
or `xorriso` run resumes with the same command.

## How the live system finds its root

`iso/files/live-rc.local` is installed in the live system. At boot it:

1. reads the volume label of every block device,
2. finds the one labelled `STORMFS`,
3. mounts it read-only,
4. publishes the compressed filesystem at
   `/run/stormfs/rootfs.squashfs`.

That path is what Calamares unpacks
([Chapter 11](11-calamares.md)). If the label is wrong or the file is missing,
the installer stops at `unpackfs` with a "source not found" error.

## Host tools

The ISO stage needs tools the build groups do not:

```sh
./blfs.sh host --iso
sudo ./blfs.sh host --iso --install
```

`xorriso`, `mksquashfs`, `grub-mkimage`, `grub-mkrescue`, `mtools` and
`mkfs.vfat`. On this machine the ISO was never built: none of them was
installed.

## Test it

```sh
./iso-builder/run_qemu /tmp/stormfs.iso
```

Boot both firmware types. QEMU defaults to BIOS; add `--efi` for the UEFI path
in `iso-builder/run_qemu`, or use a machine with a real UEFI firmware.

What to check, in order:

1. the GRUB or syslinux menu appears,
2. the kernel and the live initramfs load,
3. the live system reaches the desktop or the installer,
4. the installer finds `rootfs.squashfs`,
5. an install to a virtual disk boots.

Step 4 is where a label change or a missing live `rc.local` shows up.

## Size

The image is the compressed root filesystem plus about 40 MB of boot files. A
system with XFCE, Firefox, Chromium, LibreOffice and the SLFS set compresses to
2.5-3.5 GB. `mksquashfs -comp zstd` is faster and larger than the xz default;
the script picks zstd when the target has it.

## Resume and clean

```sh
sudo ./blfs.sh iso /tmp/stormfs.iso   # resumes at the last unfinished step
rm -rf work/iso                       # start the image again from scratch
```

`work/iso` holds a full copy of the root filesystem. It is the largest thing in
the tree; delete it when you do not need an image.
