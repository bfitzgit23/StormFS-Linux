#!/bin/sh
# initramfs-rebuild.sh <target-root>
#
# Rebuild the initramfs for the kernels installed in the target, when the
# target has an initramfs generator.  An LFS base install has none and boots
# the kernel directly, so this exits 0 with a message instead of failing the
# installation.
set -eu

root=${1:-}
[ -n "$root" ] && [ -d "$root" ] || { echo "initramfs-rebuild: no target root" >&2; exit 1; }

# Newest kernel directory, e.g. 7.3.8.
kernel=""
for d in "$root"/lib/modules/*/ "$root"/usr/lib/modules/*/; do
	[ -d "$d" ] || continue
	k=$(basename "$d")
	case $k in
		''|'*') continue ;;
	esac
	kernel=$k
done

if [ -z "$kernel" ]; then
	echo "initramfs-rebuild: no kernel modules found, nothing to do"
	exit 0
fi

# The dracut package installs this helper: one image per kernel, with the
# StormFS defaults from /etc/dracut.conf.d/stormfs.conf.
if [ -x "$root/usr/lib/stormfs/initramfs.sh" ]; then
	echo "initramfs-rebuild: /usr/lib/stormfs/initramfs.sh"
	if chroot "$root" /usr/lib/stormfs/initramfs.sh; then
		echo "initramfs-rebuild: wrote /boot/initramfs-$kernel.img"
		exit 0
	fi
	echo "initramfs-rebuild: the dracut helper failed" >&2
	exit 1
fi

if [ -x "$root/usr/bin/dracut" ] || [ -x "$root/sbin/dracut" ]; then
	echo "initramfs-rebuild: dracut for $kernel"
	chroot "$root" dracut --force "/boot/initramfs-$kernel.img" "$kernel"
	echo "initramfs-rebuild: wrote /boot/initramfs-$kernel.img"
	exit 0
fi

if [ -x "$root/sbin/mkinitramfs" ] || [ -x "$root/usr/sbin/mkinitramfs" ]; then
	echo "initramfs-rebuild: mkinitramfs for $kernel"
	chroot "$root" mkinitramfs -k "$kernel" -o "/boot/initramfs-$kernel.img"
	echo "initramfs-rebuild: wrote /boot/initramfs-$kernel.img"
	exit 0
fi

echo "initramfs-rebuild: no initramfs generator in the target; the kernel boots without one"
exit 0
