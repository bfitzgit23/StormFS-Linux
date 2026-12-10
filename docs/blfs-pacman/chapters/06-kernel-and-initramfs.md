# Chapter 6: Kernel Firmware and the Initramfs

The base system has a kernel but no firmware and no initramfs. Both are
packages here, and both are needed before the machine is usable on real
hardware.

## Why two packages

* **`linux-firmware`** is the blob tree the kernel loads at run time for Wi-Fi,
  Bluetooth, GPUs, audio codecs and some network cards. Without it the kernel
  boots, the driver loads, and then fails with a message about a missing
  `.bin` file.
* **`dracut`** writes the initramfs: the small archive the bootloader loads
  next to the kernel, which finds and mounts the real root filesystem. It also
  carries the tools needed to unlock a LUKS volume or activate an LVM volume
  group before the root filesystem exists.

Both are hand-written recipes, not table rows, because neither is a plain
`./configure && make install`:

```sh
# ./blfs-scripts/blfs.sh kernel
```

## linux-firmware 20261124

The recipe downloads `linux-firmware-20261124.tar.xz` from
`cdn.kernel.org`, checks its sha256, and installs the tree into
`/usr/lib/firmware`. The kernel looks there through
`/lib/firmware`, which is a symlink the base already provides.

Two things to know:

* **Size.** The tarball is about 680 MB and the installed tree about 1.5 GiB.
  It is the largest package in this book, and it is copied into the repository
  as well. Keep the space free.
* **The licence files stay with the blobs.** `LICENSE*`, `WHENCE` and
  `README.md` are moved into `/usr/share/licenses/linux-firmware`, so the
  package documents where every blob came from.

Firmware is optional in the sense that a machine with only wired Ethernet and
no GPU driver works without it, but the ISO does not: a live image that cannot
bring up Wi-Fi on a laptop is not much of a live image.

## dracut 113

The recipe builds dracut-ng 113 with:

```sh
./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --libdir=/usr/lib
make
make DESTDIR="$pkgdir" install
```

Then it adds two things the upstream install does not:

**A default configuration**, `/etc/dracut.conf.d/stormfs.conf`:

```text
hostonly="no"
compress="xz"
quiet="yes"
```

`hostonly="no"` builds one image that boots on any machine of this
architecture. That is what an install medium and a disk moved to another
computer need. Switch it to `"yes"` to cut size on a machine that never changes
hardware.

**A helper**, `/usr/lib/stormfs/initramfs.sh`, which `blfs.sh initramfs` calls
inside the target. It builds one image per installed kernel:

```sh
for d in /lib/modules/* /usr/lib/modules/*; do
	kver=$(basename "$d")
	dracut --force "/boot/initramfs-$kver.img" "$kver"
done
```

The `--force` matters: dracut refuses to overwrite an image it did not build,
and the second run would stop without it.

dracut is a systemd project upstream, but nothing here uses systemd. The recipe
removes `/usr/lib/systemd` from the packed tree and needs no unit file. The
initramfs itself is generated with dracut's own `dracut-init.sh`, not by
systemd.

## Building the initramfs

```sh
# ./blfs-scripts/blfs.sh initramfs
ok  initramfs built in /mnt/lfs/boot
```

That command refuses to run before the kernel group is installed:

```text
err no initramfs generator in /mnt/lfs; run './blfs.sh kernel' first
```

It records one step, `initramfs`, so a second run skips it unless `FORCE=1`.

Check the result:

```sh
# ls -l "$LFS"/boot/vmlinuz-* "$LFS"/boot/initramfs-*.img
```

Every kernel must have an image with the same version in its name. A kernel
with no image boots only if the root filesystem needs no help to mount.

## When you need an initramfs

| Root filesystem | Needs an initramfs |
|---|---|
| plain ext4, ext2, ext3 on a normal partition | no |
| Btrfs, XFS on LVM | yes |
| LUKS encrypted root | yes |
| software RAID (md) root | yes |
| root on a USB disk that may appear late | yes, with `rootdelay=` |

The base kernel stage already tries to build one: `bootstrap.sh kernel` runs
`/usr/lib/stormfs/initramfs.sh` when dracut is already installed in the target.
In a bare base system it is not, so the step is skipped there. Run
`blfs.sh kernel` and then `blfs.sh initramfs` after the base build.

## The bootloader entry

GRUB needs the initramfs name in `grub.cfg`:

```text
menuentry 'StormFS' {
	linux /boot/vmlinuz-7.3.8 root=/dev/sda2 ro quiet
	initrd /boot/initramfs-7.3.8.img
}
```

`grub-mkconfig` finds both files in `/boot` on its own when the target is
mounted. The Calamares installer runs the same initramfs step before it writes
`grub.cfg`, so an installed system has an image even when the live image did
not.

## Firmware for the running kernel only

The package installs every blob, not only the ones your hardware uses. If the
size matters, trim after install with a list of the drivers you need:

```sh
# ls /usr/lib/firmware | wc -l
# du -sh /usr/lib/firmware
```

Trimming is a local change to the installed system; the package still owns the
files it shipped. Do not edit the recipe to drop files, or the next upgrade
puts them back without telling you.

## Next

[X11, the Input Stack and GTK3](07-x11.md) builds the graphical stack.
