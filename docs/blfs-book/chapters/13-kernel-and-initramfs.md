# Chapter 13: Kernel, Firmware and Initramfs

## The kernel

The kernel comes from the LFS base, not from BLFS:

```sh
sudo ./blfs.sh base kernel
```

`KERNEL=7.4-rc6` is the default, because no 7.4.0 tarball exists yet: 7.4-rc6
is mainline and 7.3.8 is the newest stable release.

| You write | URL used | Why |
|---|---|---|
| `KERNEL=7.4-rc6` | `git.kernel.org/torvalds/t/linux-7.4-rc6.tar.gz` | mainline release candidate; kernel.org has no `v7.x/testing/` path any more |
| `KERNEL=7.3.8` | `v7.x/linux-7.3.8.tar.xz` | a normal stable release |
| `KERNEL=7.4.0` | `v7.x/linux-7.4.tar.xz` | works on the day 7.4 is tagged; kernel.org never names the first release `7.4.0` |

The file extension follows the URL, so a release candidate is downloaded and
unpacked as `.tar.gz`.

The kernel builds inside the target with the target's headers, so its modules
match the libraries the rest of the system links against.

## Firmware

`linux-firmware` gives the kernel the blobs it needs for Wi-Fi, Bluetooth, GPUs
and some audio codecs:

```sh
sudo ./blfs.sh kernel
```

That group installs `linux-firmware` and `dracut`:

* `linux-firmware` is a 680 MB download and about 1.5 GiB installed. It is the
  reason the disk requirement in [Chapter 2](02-preparing-host-and-target.md)
  is 60 GB.
* `dracut` builds the initramfs. It is a small package but it pulls in the
  tools it calls at build time.

A kernel without firmware boots on a machine with an Intel or AMD GPU and
on-board Ethernet. It does not bring up most Wi-Fi cards, and it may not light
up the panel on a laptop.

## The initramfs

```sh
sudo ./blfs.sh initramfs
```

`/usr/lib/stormfs/initramfs.sh` (installed by the dracut package) writes
`/boot/initramfs-<kver>.img` for every kernel in `/lib/modules`. You need it
when the root filesystem is:

* on LUKS,
* on LVM,
* on Btrfs with subvolumes,
* on a device whose driver is a module.

On a plain ext4 partition on a SATA disk, the kernel mounts the root without an
initramfs. Build one anyway: it costs 20 MB and it makes the system portable to
another disk layout.

## Drivers

Two packages in the `drivers` group need the kernel:

| Package | Needs |
|---|---|
| `nvidia` 620.85.02 | `/lib/modules/<version>/build` inside the target |
| `broadcom-wl` | the same, plus its 26-file patch set for the current kernel |

```sh
sudo ./blfs.sh drivers
```

The NVIDIA recipe builds its kernel module at install time, in the chroot, and
picks the newest `/lib/modules` directory. `lib32-nvidia-utils` takes the
32-bit libraries from the same `.run` file, so both packages share a version.

`broadcom-wl` ships the 2015 Broadcom STA source together with a 26-file patch
set that covers the kernel changes from 4.7 up to 7.3. Three of the files come
from the Gentoo `broadcom-sta` ebuild: one prepares for the Linux-next key API,
one replaces the gcc version test, and one drops a dead shim. The 26 files
compile against 7.3.4 on a Dell with a BCM4352, but no one built them in this
tree or against 7.3.8, so the first build may still fail on an API. Cards
handled by the in-tree `brcmfmac` driver need only `linux-firmware`.

## Order with the other groups

```text
base kernel -> blfs.sh kernel -> blfs.sh initramfs -> x11 -> ... -> installer -> iso
```

The initramfs belongs to the finished system, so it comes after the groups and
before the ISO is packed. `blfs.sh all` does exactly that.

## Check before you install the ISO

```sh
ls /mnt/lfs/boot/vmlinuz-* /mnt/lfs/boot/initramfs-*.img
sudo chroot /mnt/lfs dracut --list-modules | head
sudo chroot /mnt/lfs lsinitrd /boot/initramfs-$(ls /mnt/lfs/lib/modules | head -n1).img | head
```

`lsinitrd` must show the kernel modules for the storage driver of the root
filesystem. If it does not, the installed system reaches GRUB and then panics
with `VFS: Unable to mount root fs`.
