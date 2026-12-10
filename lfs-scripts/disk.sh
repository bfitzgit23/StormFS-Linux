#!/bin/sh
# disk.sh - prepare the partition the LFS system is built in.
#
# This is the `disk` stage of bootstrap.sh, and the manual steps of LFS chapter
# 2 as a script: pick a disk, write a partition table, make the filesystems,
# and mount the result at $LFS so that stage 1 can start.
#
#   sh disk.sh /dev/sdX              GPT: 512 MiB EFI partition + ext4 root
#   sh disk.sh /dev/sdX --bios       MBR: one ext4 root partition
#   sh disk.sh /dev/sdX --dry-run    print the commands, touch nothing
#   sh disk.sh umount                unmount $LFS/boot/efi and $LFS
#
# THIS ERASES THE WHOLE DISK.  The script refuses to continue when the disk is
# mounted, and it asks you to type the device path before it writes anything.
# --yes skips that question, for a script; there is no way to undo the write.
#
# Environment: LFS (default /mnt/lfs), ESP_SIZE (default 512M), FORCE (0|1,
# 1 also skips the "something is mounted" refusal; you should not need it).

set -u

LFS=${LFS:-/mnt/lfs}
ESP_SIZE=${ESP_SIZE:-512M}
LAYOUT=${DISK_LAYOUT:-efi}
DRY=0
ASSUME_YES=0

die() { echo "disk.sh: $*" >&2; exit 1; }
say() { printf '%s\n' "-> $*"; }

# _run <command...> - print the command, and run it unless --dry-run
_run() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] %s\n' "$*"
		return 0
	fi
	printf '   %s\n' "$*"
	"$@"
}

# _part <disk> <number> - the partition device node
_part() {
	case $1 in
		*nvme*|*mmcblk*|*loop*) printf '%sp%s\n' "$1" "$2" ;;
		*)                      printf '%s%s\n' "$1" "$2" ;;
	esac
}

# _mounted <path> - true when the device or anything under it is mounted
_mounted() {
	[ -n "$1" ] || return 1
	if command -v lsblk >/dev/null 2>&1; then
		lsblk -ln -o MOUNTPOINT "$1" 2>/dev/null | grep -q '[^[:space:]]'
		return $?
	fi
	grep -q "^$1" /proc/mounts
}

umount_lfs() {
	for m in "$LFS/boot/efi" "$LFS"; do
		if mountpoint -q "$m" 2>/dev/null; then
			say "unmount $m"
			_run umount "$m" || die "cannot unmount $m"
		fi
	done
	say "$LFS is unmounted"
}

usage() {
	cat <<EOF
usage: disk.sh <device> [options]
       disk.sh umount

  <device>        the whole disk to use, for example /dev/sda or /dev/nvme0n1.
                  Every partition on it is erased.
  --bios          MBR label and one ext4 root partition, for a BIOS boot
                  (the default is GPT with a 512 MiB EFI partition)
  --esp-size SIZE size of the EFI partition (default $ESP_SIZE, e.g. 256M)
  --mount DIR     mount point for the root filesystem (default \$LFS = $LFS)
  --yes           do not ask for confirmation (for a script)
  --dry-run       print the commands and write nothing
  -h, --help      this text

Everything is erased.  Read the plan the script prints, then type the device
path when it asks.  After this stage, run "bootstrap.sh sources".
EOF
}

# ---------------------------------------------------------------- arguments --
action=disk
dev=""
while [ $# -gt 0 ]; do
	case $1 in
		umount)      action=umount; shift ;;
		--bios)      LAYOUT=bios; shift ;;
		--efi)       LAYOUT=efi; shift ;;
		--dry-run|-n) DRY=1; shift ;;
		--yes|-y)    ASSUME_YES=1; shift ;;
		--esp-size)  [ $# -ge 2 ] || die "--esp-size needs a value"; ESP_SIZE=$2; shift 2 ;;
		--mount)     [ $# -ge 2 ] || die "--mount needs a value"; LFS=$2; shift 2 ;;
		-h|--help)   usage; exit 0 ;;
		/*)          dev=$1; shift ;;
		*)           die "unknown argument: $1 (try --help)" ;;
	esac
done

[ "$action" = umount ] && { umount_lfs; exit 0; }

[ -n "$dev" ] || { usage; die "no disk given"; }
[ -b "$dev" ] || die "$dev is not a block device"

case $LAYOUT in
	efi|bios) ;;
	*) die "unknown layout: $LAYOUT (efi or bios)" ;;
esac

# ------------------------------------------------------------- the plan ----
# GPT has an EFI partition first and the root second; the MBR layout has one
# partition only, and that one is the root.
if [ "$LAYOUT" = efi ]; then
	esp=$(_part "$dev" 1)
	root=$(_part "$dev" 2)
else
	esp=""
	root=$(_part "$dev" 1)
fi

say "disk     : $dev"
if [ "$LAYOUT" = efi ]; then
	say "layout   : GPT, partition 1 = EFI ($ESP_SIZE), partition 2 = ext4 root"
	say "erase    : ${esp} and ${root} (plus any other partition of $dev)"
else
	say "layout   : MBR, one ext4 root partition"
	say "erase    : ${root} (plus any other partition of $dev)"
fi
say "mount    : $root -> $LFS"
[ "$LAYOUT" = efi ] && say "           $esp -> $LFS/boot/efi"
[ "$DRY" = 1 ] && say "mode     : dry run, nothing is written"

# --------------------------------------------------------- safety checks ---
if _mounted "$dev" && [ "${FORCE:-0}" != 1 ]; then
	echo "disk.sh: something on $dev is mounted:" >&2
	lsblk -ln -o NAME,SIZE,MOUNTPOINT "$dev" >&2 2>/dev/null || true
	die "unmount it first (sh disk.sh umount), or set FORCE=1 if you are sure"
fi

case $LFS in
	/|/usr|/boot|/etc|/var|/home)
		die "refusing to use $LFS as the mount point" ;;
esac

if [ "$ASSUME_YES" != 1 ]; then
	printf '\nType the device path again to erase it (%s): ' "$dev"
	read -r answer || answer=""
	[ "$answer" = "$dev" ] || die "not confirmed, nothing was written"
fi

# ------------------------------------------------------------- partition ---
# A dry run only prints, so it does not need the tools to be installed.
if [ "$DRY" != 1 ]; then
	for t in wipefs lsblk; do
		command -v "$t" >/dev/null 2>&1 || die "$t not found; run \"bootstrap.sh host\""
	done
	if [ "$LAYOUT" = efi ]; then
		command -v sgdisk >/dev/null 2>&1 || die "sgdisk not found; run \"bootstrap.sh host\""
		command -v mkfs.vfat >/dev/null 2>&1 || die "mkfs.vfat not found (dosfstools)"
	else
		command -v parted >/dev/null 2>&1 || die "parted not found; run \"bootstrap.sh host\""
	fi
	command -v mkfs.ext4 >/dev/null 2>&1 || die "mkfs.ext4 not found (e2fsprogs)"
fi

say "unmount anything under $LFS"
umount_lfs

say "wipe the old signatures"
_run wipefs -a "$dev" || die "wipefs failed on $dev"

if [ "$LAYOUT" = efi ]; then
	say "write the GPT table"
	_run sgdisk --zap-all "$dev" || die "sgdisk could not clear $dev"
	_run sgdisk --set-alignment=2048 \
		--new=1:0:+"$ESP_SIZE" --typecode=1:ef00 --change-name=1:EFI \
		--new=2:0:0 --typecode=2:8300 --change-name=2:STORMFS \
		"$dev" || die "sgdisk could not partition $dev"
	_run sgdisk --print "$dev"
else
	say "write the MBR table"
	_run parted -s "$dev" mklabel msdos || die "parted could not label $dev"
	_run parted -s "$dev" mkpart primary ext4 1MiB 100% ||
		die "parted could not create the partition"
	_run parted -s "$dev" set 1 boot on
fi

# Some kernels need a hint before they re-read a fresh table.
if [ "$DRY" != 1 ] && command -v partprobe >/dev/null 2>&1; then
	partprobe "$dev" 2>/dev/null || true
	sleep 1
fi

# ------------------------------------------------------------ filesystems --
if [ "$LAYOUT" = efi ]; then
	say "format $esp as FAT32"
	_run mkfs.vfat -F32 -n EFI "$esp" || die "mkfs.vfat failed on $esp"
fi
say "format $root as ext4"
_run mkfs.ext4 -F -L STORMFS "$root" || die "mkfs.ext4 failed on $root"

# ------------------------------------------------------------------ mount --
say "mount the root filesystem at $LFS"
_run mkdir -p "$LFS"
_run mount "$root" "$LFS" || die "cannot mount $root at $LFS"

if [ "$LAYOUT" = efi ]; then
	say "mount the EFI partition at $LFS/boot/efi"
	_run mkdir -p "$LFS/boot/efi"
	_run mount "$esp" "$LFS/boot/efi" || die "cannot mount $esp at $LFS/boot/efi"
fi

# ------------------------------------------------------------------ fstab --
if [ "$DRY" != 1 ]; then
	rroot=$(blkid -s UUID -o value "$root" 2>/dev/null || true)
	resp=""
	[ "$LAYOUT" = efi ] && resp=$(blkid -s UUID -o value "$esp" 2>/dev/null || true)
	printf '\nUUIDs for /etc/fstab in the finished system (chapter 9):\n'
	printf '  UUID=%s  /          ext4  defaults  1 1\n' "${rroot:-<root-uuid>}"
	[ "$LAYOUT" = efi ] &&
		printf '  UUID=%s  /boot/efi  vfat  umask=0077  0 2\n' "${resp:-<efi-uuid>}"
	printf '\nKeep these lines: the bootloader step needs the same UUIDs.\n'
fi

say "done. Next: ./bootstrap.sh sources"
