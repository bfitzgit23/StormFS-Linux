#!/bin/sh
#
# boot.sh - write /etc/fstab and install GRUB for the base system at $LFS.
#
# This is the `boot` stage of bootstrap.sh, and LFS chapter 10 as a script:
# the fstab of the new system, the GRUB defaults, then grub-install and
# grub-mkconfig, run inside the chroot.
#
#   sudo sh boot.sh                 EFI when $LFS/boot/efi is mounted, else BIOS
#   sudo sh boot.sh --bios          force the i386-pc install
#   sudo sh boot.sh --efi           force x86_64-efi into /boot/efi
#   sudo sh boot.sh --disk /dev/sdX write the BIOS boot code to that disk
#   sh boot.sh --dry-run            print the plan, write nothing
#
# The disk comes from the mount of $LFS (sda2 -> sda, nvme0n1p2 -> nvme0n1), so
# --disk is only needed when the root partition is on a different disk than
# the boot code.
#
# UEFI installs write the boot entry to NVRAM.  In a chroot that often fails;
# the script then retries with --no-nvram --removable, which puts
# EFI/BOOT/BOOTX64.EFI on the ESP and boots without an NVRAM entry.
#
# Environment: LFS (default /mnt/lfs).

set -u
umask 022

HERE=$(cd "$(dirname "$0")" && pwd)
LFS=${LFS:-/mnt/lfs}
export LFS
export LFS_SCRIPTS_DIR=$HERE
. "$HERE/lib/common.sh"

DRY=0
ASSUME_YES=0
FORCE_FSTAB=0
MODE=auto
DISK=

die() { echo "boot.sh: $*" >&2; exit 1; }
say() { printf '%s\n' "-> $*"; }

run() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] %s\n' "$*"
		return 0
	fi
	printf '   %s\n' "$*"
	"$@"
}

usage() {
	cat <<EOF
usage: $0 [--disk DEV] [--bios|--efi] [--dry-run] [--yes]

  --disk DEV  disk that gets the boot code (default: the disk of \$LFS)
  --bios      write the i386-pc boot code to the disk
  --efi       install x86_64-efi into \$LFS/boot/efi
  --dry-run   print the plan and write nothing
  --yes       skip the confirmation
  --force-fstab  replace an existing /etc/fstab (default: keep it)

Default mode: EFI when \$LFS/boot/efi is a mount point, BIOS otherwise.
Environment: LFS (default $LFS).
EOF
}

while [ $# -gt 0 ]; do
	case $1 in
		--disk) DISK=$2; shift 2 ;;
		--bios) MODE=bios; shift ;;
		--efi)  MODE=efi; shift ;;
		--dry-run) DRY=1; shift ;;
		--yes|-y) ASSUME_YES=1; shift ;;
		--force-fstab) FORCE_FSTAB=1; shift ;;
		--target) LFS=$2; export LFS; shift 2 ;;
		-h|--help) usage; exit 0 ;;
		*) usage; die "unknown argument: $1" ;;
	esac
done

# --------------------------------------------------------------- checks -----
# --dry-run writes nothing, so it does not need root.
if [ "$DRY" != 1 ]; then
	[ "$(id -u)" = 0 ] || die "the bootloader stage must run as root"
fi
[ -d "$LFS/etc" ] || die "$LFS is not a built system (no /etc); run the base stage first"

_mountpoint() {
	if command -v mountpoint >/dev/null 2>&1; then
		mountpoint -q "$1"
	else
		grep -q " $1 " /proc/mounts
	fi
}

_mountpoint "$LFS" || die "$LFS is not mounted"

if [ -x "$LFS/usr/sbin/grub-install" ]; then
	GRUB_INSTALL=/usr/sbin/grub-install
elif [ -x "$LFS/usr/bin/grub-install" ]; then
	GRUB_INSTALL=/usr/bin/grub-install
else
	die "grub-install is not in $LFS; grub is a chapter 8 package, build pcman's grub first"
fi

if ! ls "$LFS"/boot/vmlinuz-* >/dev/null 2>&1; then
	echo "boot.sh: warning: no /boot/vmlinuz-* in $LFS; install the kernel first" >&2
fi

# ------------------------------------------------------------- devices ------
_rootdev=$(findmnt -no SOURCE --target "$LFS" 2>/dev/null |
	awk 'NR==1 {print $1}')
if [ -z "$_rootdev" ]; then
	_rootdev=$(awk -v t="$LFS" '$2 == t {print $1; exit}' /proc/mounts)
fi
[ -n "$_rootdev" ] || die "cannot find the device mounted at $LFS"

_rootfs=$(findmnt -no FSTYPE --target "$LFS" 2>/dev/null | head -n1)
[ -n "$_rootfs" ] || _rootfs=ext4

_rootuuid=$(blkid -s UUID -o value "$_rootdev" 2>/dev/null)
[ -n "$_rootuuid" ] || die "no UUID for $_rootdev (blkid)"

# sda2 -> sda, nvme0n1p2 -> nvme0n1, mmcblk0p1 -> mmcblk0
_disk_of() {
	case $1 in
		*nvme*|*mmcblk*|*loop*) printf '%s\n' "${1%p[0-9]*}" ;;
		*)                      printf '%s\n' "${1%[0-9]*}" ;;
	esac
}
[ -n "$DISK" ] || DISK=$(_disk_of "$_rootdev")
[ -n "$DISK" ] || die "cannot work out the disk of $_rootdev; pass --disk"

if [ "$MODE" = auto ]; then
	if _mountpoint "$LFS/boot/efi"; then MODE=efi; else MODE=bios; fi
fi

EFI_DEV=
EFI_UUID=
if [ "$MODE" = efi ]; then
	_mountpoint "$LFS/boot/efi" ||
		die "$LFS/boot/efi is not mounted; mount the ESP there or use --bios"
	EFI_DEV=$(findmnt -no SOURCE --target "$LFS/boot/efi" 2>/dev/null | awk 'NR==1 {print $1}')
	EFI_UUID=$(blkid -s UUID -o value "$EFI_DEV" 2>/dev/null)
	[ -n "$EFI_UUID" ] || die "no UUID for the ESP $EFI_DEV"
fi

say "target:   $LFS"
say "root:     $_rootdev ($_rootfs, UUID $_rootuuid)"
say "disk:     $DISK"
say "mode:     $MODE"
[ "$MODE" = efi ] && say "esp:      $EFI_DEV (UUID $EFI_UUID)"

if [ "$ASSUME_YES" != 1 ] && [ "$DRY" != 1 ]; then
	printf 'write /etc/fstab and the boot code on %s? [y/N] ' "$DISK"
	read -r _a || _a=n
	case $_a in y|Y|yes|YES) ;; *) die "stopped, nothing written" ;; esac
fi

# --------------------------------------------------------------- fstab ------
FSTAB=$LFS/etc/fstab
_fstab_new=$(mktemp "${TMPDIR:-/tmp}/fstab.XXXXXX") || die "mktemp failed"
{
	echo "# /etc/fstab - written by lfs-scripts/boot.sh"
	echo "# <file system> <mount point> <type> <options> <dump> <pass>"
	printf 'UUID=%s\t/\t\t%s\tdefaults\t0 1\n' "$_rootuuid" "$_rootfs"
	if [ "$MODE" = efi ]; then
		printf 'UUID=%s\t/boot/efi\tvfat\tumask=0077\t0 2\n' "$EFI_UUID"
	fi
	if command -v lsblk >/dev/null 2>&1; then
		lsblk -ln -o NAME,FSTYPE "$DISK" 2>/dev/null | while read -r _n _fs; do
			[ "$_fs" = swap ] || continue
			_su=$(blkid -s UUID -o value "/dev/$_n" 2>/dev/null)
			[ -n "$_su" ] || continue
			printf 'UUID=%s\tnone\t\tswap\tsw\t0 0\n' "$_su"
		done
	fi
} > "$_fstab_new" || die "cannot write $_fstab_new"

# ------------------------------------------------------------- grub.conf ----
GRUB_DEFAULT=$LFS/etc/default/grub
_grub_new=$(mktemp "${TMPDIR:-/tmp}/grub.XXXXXX") || die "mktemp failed"
cat > "$_grub_new" <<'EOF'
GRUB_DISTRIBUTOR="LFS"
GRUB_TIMEOUT=5
GRUB_DEFAULT=0
GRUB_CMDLINE_LINUX_DEFAULT="quiet"
GRUB_CMDLINE_LINUX=""
GRUB_DISABLE_OS_PROBER=false
EOF

if [ "$DRY" = 1 ]; then
	say "would write $FSTAB:"
	sed 's/^/   /' "$_fstab_new"
	say "would write $GRUB_DEFAULT (if the file does not exist)"
elif [ -s "$FSTAB" ] && [ "$FORCE_FSTAB" != 1 ]; then
	# A hand-written fstab wins: it may describe more than this script knows.
	say "keeping the existing $FSTAB (use --force-fstab to replace it)"
else
	[ -f "$FSTAB" ] && cp -p "$FSTAB" "$FSTAB.before-boot.$(date +%Y%m%d%H%M%S)"
	install -m 0644 "$_fstab_new" "$FSTAB"
	say "wrote $FSTAB"
fi
rm -f "$_fstab_new"

# The grub defaults are separate from the fstab decision: grub-mkconfig needs
# the file even when the fstab is the one you wrote by hand.
if [ "$DRY" != 1 ]; then
	mkdir -p "$LFS/etc/default"
	[ -f "$GRUB_DEFAULT" ] || install -m 0644 "$_grub_new" "$GRUB_DEFAULT"
	say "grub defaults: $GRUB_DEFAULT"
fi
rm -f "$_grub_new"

# ---------------------------------------------------------------- grub ------
_mountfs

_efivars_mounted=0
if [ "$MODE" = efi ] && [ -d /sys/firmware/efi/efivars ] && [ "$DRY" != 1 ]; then
	mkdir -p "$LFS/sys/firmware/efi/efivars"
	if ! _mountpoint "$LFS/sys/firmware/efi/efivars"; then
		mount -t efivarfs efivarfs "$LFS/sys/firmware/efi/efivars" 2>/dev/null && _efivars_mounted=1
	fi
fi

if [ "$MODE" = efi ]; then
	if [ "$DRY" = 1 ]; then
		run "$GRUB_INSTALL --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=LFS --recheck (in the chroot)"
	else
		if ! _chroot "$GRUB_INSTALL --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=LFS --recheck"; then
			say "NVRAM write failed; retrying with --no-nvram --removable"
			_chroot "$GRUB_INSTALL --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=LFS --recheck --no-nvram --removable" ||
				die "grub-install (x86_64-efi) failed"
		fi
	fi
else
	if [ "$DRY" = 1 ]; then
		run "$GRUB_INSTALL --target=i386-pc --recheck $DISK (in the chroot)"
	else
		_chroot "$GRUB_INSTALL --target=i386-pc --recheck $DISK" ||
			die "grub-install (i386-pc) on $DISK failed"
	fi
fi

if [ "$DRY" = 1 ]; then
	run "grub-mkconfig -o /boot/grub/grub.cfg (in the chroot)"
else
	_chroot "mkdir -p /boot/grub && grub-mkconfig -o /boot/grub/grub.cfg" ||
		die "grub-mkconfig failed"
	say "bootloader installed; $LFS/boot/grub/grub.cfg is written"
fi

[ "$_efivars_mounted" = 1 ] && umount "$LFS/sys/firmware/efi/efivars" 2>/dev/null
_umountfs
exit 0
