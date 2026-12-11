#!/bin/sh
#
# mkiso.sh - turn a finished StormFS rootfs into one bootable hybrid ISO.
#
# The ISO boots on UEFI (GRUB EFI image in a FAT efiboot.img) and on legacy
# BIOS (syslinux/isolinux from the syslinux 6.03 sources).  The root filesystem
# is shipped as a squashfs and mounted by a live initramfs, so the ISO also
# works as a live medium for the Calamares installer.
#
# Every step is recorded in <work>/.state and logged in <work>/logs/<step>.log.
# If a build fails, is cancelled or the machine reboots, run the same command
# again: finished steps are skipped and only the unfinished ones run.
#
#   mkiso.sh --rootfs /mnt/lfs --output iso/stormfs-20261210.iso
#
# Steps, in order:
#   check      host tools, kernel and module tree
#   prepare    clean work tree
#   overlay    copy the rootfs into the work tree (source is never modified)
#   squashfs   compress the copied tree
#   initramfs  live initramfs (dracut when present, venom mkinitramfs otherwise)
#   efi        GRUB EFI image + FAT efiboot.img
#   syslinux   isolinux files for legacy BIOS
#   iso        xorriso hybrid image
#
# POSIX sh.  Needs root only for the chroot mounts; nothing here writes to the
# source rootfs except a bind-mounted /dev, /proc, /sys and a tmpfs on /tmp,
# all of which are removed on exit.

set -u
# Functions are called through step_run by name, which shellcheck cannot see.
# shellcheck disable=SC2329

VERSION=0.1.0
HERE=$(cd "$(dirname "$0")" && pwd)
BLFS_ROOT=$(cd "$HERE/.." 2>/dev/null && pwd)
LABEL=STORMFS
SYSLINUX_VER=6.03
SYSLINUX_URL="https://mirrors.edge.kernel.org/pub/linux/utils/boot/syslinux/syslinux-$SYSLINUX_VER.tar.xz"

ROOTFS=
OUTPUT=
WORK=${WORK:-$BLFS_ROOT/work/iso}
JOBS=$(nproc 2>/dev/null || echo 2)
RESUME=1
KEEP=0

# --------------------------------------------------------------- output -----
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
	c_off=$(printf '\033[0m'); c_blu=$(printf '\033[34m')
	c_grn=$(printf '\033[32m'); c_yel=$(printf '\033[33m'); c_red=$(printf '\033[31m')
else
	c_off='' c_blu='' c_grn='' c_yel='' c_red=''
fi
say()  { printf '%s->%s %s\n' "$c_blu" "$c_off" "$*"; }
ok()   { printf '%s ok %s %s\n' "$c_grn" "$c_off" "$*"; }
warn() { printf '%swarn%s %s\n' "$c_yel" "$c_off" "$*" >&2; }
fail() { printf '%sERR %s %s\n' "$c_red" "$c_off" "$*" >&2; }
die()  { fail "$*"; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

usage() {
	cat <<EOF
mkiso.sh $VERSION - build a hybrid BIOS/UEFI ISO from a StormFS rootfs

usage: $0 --rootfs DIR [options]

  --rootfs DIR    finished system to package (required)
  --output FILE   ISO path (default: iso/stormfs-YYYYMMDD.iso)
  --jobs N        mksquashfs/xz threads (default: $JOBS)
  --work DIR      build tree (default: $WORK)
  --no-resume     forget finished steps and start over
  --keep          keep the scratch downloads and syslinux tree
  -h, --help      this text

Re-running the same command resumes: finished steps are skipped, failed or
interrupted steps run again.  Logs: <work>/logs/<step>.log, state:
<work>/.state.  Set TUI=plain to stop the plain progress output.
EOF
}

# ----------------------------------------------------------- arguments ------
while [ $# -gt 0 ]; do
	case $1 in
		--rootfs)   [ $# -ge 2 ] || { usage >&2; exit 2; }; ROOTFS=$2; shift 2 ;;
		--output)   [ $# -ge 2 ] || { usage >&2; exit 2; }; OUTPUT=$2; shift 2 ;;
		--jobs)     [ $# -ge 2 ] || { usage >&2; exit 2; }; JOBS=$2; shift 2 ;;
		--work)     [ $# -ge 2 ] || { usage >&2; exit 2; }; WORK=$2; shift 2 ;;
		--no-resume) RESUME=0; shift ;;
		--keep)     KEEP=1; shift ;;
		-h|--help)  usage; exit 0 ;;
		*)          fail "unknown option: $1"; usage >&2; exit 2 ;;
	esac
done

[ -n "$ROOTFS" ] || { fail "--rootfs is required"; usage >&2; exit 2; }
[ -d "$ROOTFS" ] || die "rootfs does not exist: $ROOTFS"
ROOTFS=$(cd "$ROOTFS" && pwd)
[ -n "$OUTPUT" ] || OUTPUT=$BLFS_ROOT/iso/stormfs-$(date +%Y%m%d).iso
case $OUTPUT in /*) ;; *) OUTPUT=$(pwd)/$OUTPUT ;; esac
OUTDIR=$(dirname "$OUTPUT")
mkdir -p "$OUTDIR"

STATE=$WORK/.state
LOGS=$WORK/logs
LIVE=$WORK/live
TMP=$WORK/tmp
mkdir -p "$WORK" "$LOGS" "$TMP"
[ "$RESUME" = 1 ] || { rm -rf "$LIVE" "$TMP"; : > "$STATE"; }

# ------------------------------------------------------------ step state ----
step_state() { [ -f "$STATE" ] && sed -n "s/^$1=//p" "$STATE" | tail -n1; }
step_set() {
	if [ -f "$STATE" ]; then
		grep -v "^$1=" "$STATE" > "$STATE.new" 2>/dev/null || true
		mv "$STATE.new" "$STATE"
	fi
	printf '%s=%s\n' "$1" "$2" >> "$STATE"
}

step_run() {
	id=$1; fn=$2
	if [ "$RESUME" = 1 ] && [ "$(step_state "$id")" = ok ]; then
		printf '%sskip%s %s (done)\n' "$c_yel" "$c_off" "$id"
		return 0
	fi
	step_set "$id" running
	say "step $id"
	if "$fn" >> "$LOGS/$id.log" 2>&1; then
		step_set "$id" ok
		return 0
	fi
	step_set "$id" fail
	fail "step $id failed - log: $LOGS/$id.log"
	tail -n 30 "$LOGS/$id.log" >&2
	return 1
}

# ---------------------------------------------------------------- mounts ----
MUMS=""
add_mount() { MUMS="$MUMS$1
"; }

umount_all() {
	[ -n "$MUMS" ] || return 0
	printf '%s' "$MUMS" | while IFS= read -r m; do
		[ -n "$m" ] || continue
		umount "$m" 2>/dev/null || umount -l "$m" 2>/dev/null || true
	done
	MUMS=""
}

cleanup() {
	trap - INT TERM EXIT
	umount_all
}
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM
trap 'cleanup' EXIT

is_root() { [ "$(id -u)" = 0 ]; }

# ------------------------------------------------------------ host tools ----
# ../lib/deps.sh knows the package names of every distribution.  Use it when it
# is there; otherwise fall back to a local list.
host_check() {
	need="xorriso mksquashfs mkfs.vfat mcopy mmd grub-mkimage tar"
	miss=""
	for t in $need; do
		have "$t" || miss="$miss $t"
	done
	[ -n "$miss" ] || { ok "host tools present"; return 0; }

	warn "missing host tools:$miss"
	helper=$HERE/../lib/deps.sh
	if [ -f "$helper" ]; then
		# deps.sh calls these helpers, so define them before sourcing.
		is_root() { [ "$(id -u)" = 0 ]; }
		err() { fail "$*"; }
		msg() { say "$*"; }
		# shellcheck source=/dev/null
		. "$helper"
		mgr=$(host_manager 2>/dev/null || echo unknown)
		pkgs=""
		for t in $miss; do
			case $t in
				mksquashfs) p=squashfs-tools ;;
				mkfs.vfat)  p=dosfstools ;;
				mcopy|mmd)  p=mtools ;;
				grub-mkimage) p=$(map_tool grub "$mgr" 2>/dev/null || echo grub) ;;
				*)          p=$t ;;
			esac
			case " $pkgs " in *" $p "*) ;; *) pkgs="$pkgs $p" ;; esac
		done
		fail "install them, then run this command again:"
		fail "  $(install_cmd "$mgr" "$pkgs" 2>/dev/null || echo "install:$pkgs")"
	else
		fail "install: xorriso squashfs-tools mtools dosfstools grub"
	fi
	return 1
}

# ------------------------------------------------------------- helpers ------
kernel_ver() {
	for d in "$ROOTFS"/lib/modules/* "$ROOTFS"/usr/lib/modules/*; do
		[ -d "$d" ] && basename "$d"
	done | sort -V | tail -n1
}

kernel_image() {
	ver=$1
	for k in "$ROOTFS/boot/vmlinuz-$ver" "$ROOTFS/boot/vmlinuz" \
	         "$ROOTFS/boot/bzImage" "$ROOTFS/boot/vmlinuz-linux" \
	         "$ROOTFS/boot/kernel-$ver"; do
		[ -f "$k" ] && { printf '%s\n' "$k"; return 0; }
	done
	return 1
}

distro_name() {
	for f in "$ROOTFS/usr/lib/os-release" "$ROOTFS/etc/os-release"; do
		[ -f "$f" ] || continue
		n=$(sed -n 's/^PRETTY_NAME=//p' "$f" | head -n1)
		[ -n "$n" ] && break
	done
	[ -n "${n:-}" ] || n="StormFS Linux"
	# strip quotes and the characters that would break the menu templates
	n=$(printf '%s' "$n" | tr -d '"' | tr -d '\n' | tr -d '&/\\|')
	printf '%s\n' "${n:-StormFS Linux}"
}

grub_dir() {
	for d in /usr/lib/grub/x86_64-efi /usr/lib64/grub/x86_64-efi \
	         /usr/share/grub/x86_64-efi /usr/lib/grub2/x86_64-efi \
	         "$ROOTFS/usr/lib/grub/x86_64-efi" "$ROOTFS/usr/share/grub/x86_64-efi"; do
		[ -d "$d" ] && { printf '%s\n' "$d"; return 0; }
	done
	return 1
}

squashfs_ok() {
	[ -s "$1" ] || return 1
	magic=$(dd if="$1" bs=4 count=1 2>/dev/null | od -An -c 2>/dev/null | tr -d ' \n')
	case $magic in *hsqs*) return 0 ;; esac
	return 1
}

# ---------------------------------------------------------------- steps -----
do_check() {
	[ -d "$ROOTFS/usr" ] || die "not a finished system: $ROOTFS/usr is missing"
	host_check || return 1

	# refuse a rootfs with something still mounted below it
	if have findmnt; then
		bad=$(findmnt -rn -o TARGET | grep -F "$ROOTFS/" | grep -vF "$ROOTFS/tmp" || true)
		[ -z "$bad" ] || die "filesystems are mounted below $ROOTFS:
$bad
unmount them first"
	fi

	KVER=$(kernel_ver)
	[ -n "$KVER" ] || die "no kernel module tree under $ROOTFS/lib/modules"
	KERNEL=$(kernel_image "$KVER") || die "no kernel image in $ROOTFS/boot for $KVER"
	DISTRONAME=$(distro_name)
	GRUBDIR=$(grub_dir) || die "grub x86_64-efi modules not found (host or target)"

	# One decision, used by both the squashfs and the initramfs step.
	MODE=vendor
	for d in usr/bin/dracut sbin/dracut usr/sbin/dracut bin/dracut; do
		[ -x "$ROOTFS/$d" ] && { MODE=dracut; break; }
	done
	printf '%s\n' "$MODE" > "$WORK/.mode"
	say "initramfs : $MODE"

	say "distro    : $DISTRONAME"
	say "rootfs    : $ROOTFS"
	say "kernel    : $KERNEL ($KVER)"
	say "grub      : $GRUBDIR"
	say "output    : $OUTPUT"
}

do_prepare() {
	rm -rf "$LIVE" "$WORK/syslinux-$SYSLINUX_VER"
	mkdir -p "$LIVE/boot/grub/fonts" "$LIVE/boot/grub/x86_64-efi" \
	         "$LIVE/isolinux" "$LIVE/efi/boot"
}

do_overlay() {
	mkdir -p "$LIVE/rootfs"
	# Copy, never bind-mount: the source rootfs stays untouched and read-only.
	for d in home tmp dev proc sys run sources build var/cache var/tmp var/log; do
		mkdir -p "$LIVE/rootfs/$d"
	done
	if ! tar -C "$ROOTFS" --exclude=./proc --exclude=./sys --exclude=./dev \
		--exclude=./run --exclude=./tmp --exclude=./sources \
		--exclude=./build --exclude=./var/cache --exclude=./var/tmp \
		--exclude=./var/log --exclude=./home --exclude=./swapfile -cf - . |
		tar -C "$LIVE/rootfs" -xf -; then
		die "copying the rootfs failed"
	fi
	# Live-session markers, so software can tell the two modes apart.
	printf 'StormFS live session\n' > "$LIVE/rootfs/etc/stormfs-live"

	# Publish the compressed root filesystem at /run/stormfs/rootfs.squashfs
	# for the installer.  This replaces rc.local in the live copy only; the
	# source rootfs is not touched.
	if [ -f "$HERE/files/live-rc.local" ]; then
		mkdir -p "$LIVE/rootfs/etc/rc.d"
		install -m755 "$HERE/files/live-rc.local" "$LIVE/rootfs/etc/rc.d/rc.local"
	fi
	if [ -d "$HERE/files/live-overlay" ]; then
		cp -a "$HERE/files/live-overlay/." "$LIVE/rootfs/" 2>/dev/null || true
	fi
	ok "rootfs copied to $LIVE/rootfs"
}

do_squashfs() {
	if [ "$(cat "$WORK/.mode" 2>/dev/null || echo vendor)" = dracut ]; then
		SQ=$LIVE/LiveOS/squashfs.img
		mkdir -p "$LIVE/LiveOS"
	else
		SQ=$LIVE/boot/rootfs.sfs
	fi
	rm -f "$SQ"
	mksquashfs "$LIVE/rootfs" "$SQ" \
		-b 1048576 -comp xz -noappend -processors "$JOBS" \
		> "$LOGS/squashfs.detail" 2>&1 ||
		die "mksquashfs failed (see $LOGS/squashfs.detail)"
	squashfs_ok "$SQ" || die "squashfs is not readable: $SQ"
	ok "squashfs: $SQ ($(du -h "$SQ" | awk '{print $1}'))"
}

# Mount the pieces a chroot needs, and record them for the exit trap.
chroot_pre() {
	for m in dev proc sys; do
		[ -d "$ROOTFS/$m" ] || mkdir -p "$ROOTFS/$m"
		if ! mountpoint -q "$ROOTFS/$m"; then
			case $m in
				dev)  mount --bind /dev "$ROOTFS/dev" || return 1
				      mountpoint -q "$ROOTFS/dev/pts" || mount --bind /dev/pts "$ROOTFS/dev/pts"
				      add_mount "$ROOTFS/dev/pts" ;;
				proc) mount -t proc proc "$ROOTFS/proc" || return 1 ;;
				sys)  mount -t sysfs sysfs "$ROOTFS/sys" || return 1 ;;
			esac
			add_mount "$ROOTFS/$m"
		fi
	done
	# A tmpfs on /tmp keeps the scripts we copy in out of the real rootfs.
	if ! mountpoint -q "$ROOTFS/tmp"; then
		mount -t tmpfs -o mode=1777 tmpfs "$ROOTFS/tmp" || return 1
		add_mount "$ROOTFS/tmp"
	fi
}

in_target() {
	chroot "$ROOTFS" /usr/bin/env -i HOME=/root TERM=dumb \
		PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
		/bin/sh -e -c "$*"
}

do_initramfs() {
	[ "$(id -u)" = 0 ] || die "the initramfs step needs root (chroot mounts)"
	chroot_pre || die "cannot mount dev/proc/sys in the rootfs"

	dracut_bin=
	for d in usr/bin/dracut sbin/dracut usr/sbin/dracut bin/dracut; do
		[ -x "$ROOTFS/$d" ] && { dracut_bin=/$d; break; }
	done

	if [ -n "$dracut_bin" ]; then
		MODE=dracut
		say "initramfs: dracut ($dracut_bin)"
		# dmsquash-live finds LiveOS/squashfs.img on the CDLABEL volume.
		in_target "$dracut_bin --force --no-hostonly --add 'dmsquash-live' \
			--add-drivers 'overlay squashfs loop cdrom sr_mod' \
			/tmp/stormfs-initrd $KVER" || die "dracut failed"
		cp "$ROOTFS/tmp/stormfs-initrd" "$LIVE/boot/initrd" || die "dracut produced no initramfs"
		rm -f "$ROOTFS/tmp/stormfs-initrd"
		ARGS_NORMAL="root=live:CDLABEL=$LABEL rd.live.image rd.live.overlay.overlayfs=1 quiet"
		ARGS_DEBUG="root=live:CDLABEL=$LABEL rd.live.image rd.live.overlay.overlayfs=1 rd.shell rd.debug verbose"
		ARGS_RAM="root=live:CDLABEL=$LABEL rd.live.image rd.live.ram=1 quiet"
		ARGS_RAMDEBUG="root=live:CDLABEL=$LABEL rd.live.image rd.live.ram=1 rd.shell rd.debug verbose"
	else
		MODE=vendor
		say "initramfs: no dracut in the rootfs, using the venom mkinitramfs fallback"
		for f in mkinitramfs init.in; do
			[ -s "$TMP/$f" ] || wget -c --tries=3 --waitretry=5 \
				--connect-timeout=30 --read-timeout=60 -O "$TMP/$f" \
				"https://raw.githubusercontent.com/venomlinux/mkinitramfs/master/$f" ||
				die "cannot fetch $f"
		done
		install -m755 "$TMP/mkinitramfs" "$ROOTFS/tmp/mkinitramfs"
		install -m644 "$TMP/init.in" "$ROOTFS/tmp/init"
		: > "$ROOTFS/tmp/mkinitramfs.conf"
		[ -f "$HERE/files/liveiso.hook" ] && install -m644 "$HERE/files/liveiso.hook" "$ROOTFS/tmp/liveiso.hook"
		hook=
		[ -f "$ROOTFS/tmp/liveiso.hook" ] && hook="-a liveiso"
		# shellcheck disable=SC2086
		in_target "/tmp/mkinitramfs -c /tmp/mkinitramfs.conf -k '$KVER' \
			-i /tmp/init $hook -o /tmp/initrd" || die "mkinitramfs failed"
		cp "$ROOTFS/tmp/initrd" "$LIVE/boot/initrd" || die "mkinitramfs produced no initramfs"
		rm -f "$ROOTFS/tmp/initrd" "$ROOTFS/tmp/init" "$ROOTFS/tmp/mkinitramfs" \
		      "$ROOTFS/tmp/mkinitramfs.conf" "$ROOTFS/tmp/liveiso.hook"
		ARGS_NORMAL="quiet"
		ARGS_DEBUG="verbose"
		ARGS_RAM="quiet ram"
		ARGS_RAMDEBUG="verbose ram"
	fi

	cp "$KERNEL" "$LIVE/boot/vmlinuz" || die "cannot copy the kernel"
	[ -s "$LIVE/boot/initrd" ] || die "empty initramfs"
	# The menu templates need the same arguments the initramfs was built for.
	{
		printf 'MODE=%s\n' "$MODE"
		printf 'ARGS_NORMAL=%s\n' "$ARGS_NORMAL"
		printf 'ARGS_DEBUG=%s\n' "$ARGS_DEBUG"
		printf 'ARGS_RAM=%s\n' "$ARGS_RAM"
		printf 'ARGS_RAMDEBUG=%s\n' "$ARGS_RAMDEBUG"
	} > "$WORK/bootargs"
	ok "initramfs ($MODE): $(du -h "$LIVE/boot/initrd" | awk '{print $1}')"
}

do_efi() {
	[ -n "${GRUBDIR:-}" ] || GRUBDIR=$(grub_dir) || die "no grub x86_64-efi modules"
	mkdir -p "$LIVE/boot/grub/x86_64-efi" "$LIVE/boot/grub/fonts" "$LIVE/efi/boot"

	# modules for the menu (insmod) at boot time
	cp -a "$GRUBDIR"/*.mod "$LIVE/boot/grub/x86_64-efi/" 2>/dev/null || true
	cp -a "$GRUBDIR"/*.lst "$LIVE/boot/grub/x86_64-efi/" 2>/dev/null || true
	for f in "$ROOTFS/usr/share/grub/unicode.pf2" /usr/share/grub/unicode.pf2; do
		[ -f "$f" ] && { cp "$f" "$LIVE/boot/grub/fonts/unicode.pf2"; break; }
	done

	cat > "$TMP/early.cfg" <<'EOF'
search --no-floppy --set=root --file /boot/vmlinuz
set prefix=($root)/boot/grub
insmod all_video
insmod gfxterm
terminal_output gfxterm
configfile $prefix/grub.cfg
EOF

	grub-mkimage -O x86_64-efi -d "$GRUBDIR" -p /boot/grub -c "$TMP/early.cfg" \
		-o "$LIVE/efi/boot/bootx64.efi" \
		iso9660 normal search search_fs_file part_gpt part_msdos fat \
		all_video gfxterm png linux configfile echo test serial terminal \
		|| die "grub-mkimage failed"

	# 8 MiB FAT image.  mtools keeps this rootless; fall back to a loop mount.
	IMG=$LIVE/boot/efiboot.img
	rm -f "$IMG"
	dd if=/dev/zero of="$IMG" bs=1M count=8 2>/dev/null || die "cannot create efiboot.img"
	mkfs.vfat -n STORM-UEFI "$IMG" >/dev/null || die "mkfs.vfat failed"
	if have mcopy && have mmd; then
		mmd -i "$IMG" ::/EFI ::/EFI/BOOT || die "mmd failed"
		mcopy -i "$IMG" "$LIVE/efi/boot/bootx64.efi" ::/EFI/BOOT/bootx64.efi ||
			die "mcopy failed"
	else
		mkdir -p "$TMP/efi"
		mount -o loop "$IMG" "$TMP/efi" || die "cannot mount efiboot.img"
		add_mount "$TMP/efi"
		mkdir -p "$TMP/efi/EFI/BOOT"
		cp "$LIVE/efi/boot/bootx64.efi" "$TMP/efi/EFI/BOOT/bootx64.efi"
		sync
		umount "$TMP/efi"
		MUMS=""
	fi
	[ -s "$IMG" ] || die "efiboot.img is empty"
	ok "EFI image: $(du -h "$IMG" | awk '{print $1}')"
}

do_syslinux() {
	if [ ! -d "$TMP/syslinux-$SYSLINUX_VER" ]; then
		[ -s "$TMP/syslinux-$SYSLINUX_VER.tar.xz" ] ||
			wget -c --tries=3 --waitretry=5 --connect-timeout=30 --read-timeout=60 \
				-O "$TMP/syslinux-$SYSLINUX_VER.tar.xz" "$SYSLINUX_URL" ||
			die "cannot download syslinux $SYSLINUX_VER"
		say "syslinux archive sha256: $(sha256sum "$TMP/syslinux-$SYSLINUX_VER.tar.xz" | cut -d' ' -f1)" >&2
		tar -xf "$TMP/syslinux-$SYSLINUX_VER.tar.xz" -C "$TMP" ||
			die "cannot unpack syslinux"
	fi
	SRC=$TMP/syslinux-$SYSLINUX_VER/bios
	[ -d "$SRC" ] || die "syslinux tree is incomplete: $SRC"
	for f in core/isolinux.bin com32/chain/chain.c32 \
	         com32/elflink/ldlinux/ldlinux.c32 com32/libutil/libutil.c32 \
	         com32/lib/libcom32.c32 com32/menu/vesamenu.c32 com32/menu/menu.c32 \
	         com32/modules/reboot.c32 com32/modules/poweroff.c32; do
		[ -f "$SRC/$f" ] || die "syslinux file missing: $f"
		cp "$SRC/$f" "$LIVE/isolinux/"
	done
	[ -s "$SRC/mbr/isohdpfx.bin" ] || die "isohdpfx.bin missing"
	ok "isolinux files copied"
}

do_iso() {
	[ -f "$WORK/bootargs" ] || die "no $WORK/bootargs: the initramfs step did not run"
	# shellcheck disable=SC1090,SC1091
	. "$WORK/bootargs"

	# menu templates, with the arguments the chosen initramfs needs
	cp "$HERE/files/grub.cfg" "$LIVE/boot/grub/grub.cfg"
	cp "$HERE/files/isolinux.cfg" "$LIVE/isolinux/isolinux.cfg"
	for f in "$LIVE/boot/grub/grub.cfg" "$LIVE/isolinux/isolinux.cfg"; do
		sed -e "s|@DISTRONAME@|$DISTRONAME|g" \
		    -e "s|@ARGS_NORMAL@|${ARGS_NORMAL:-quiet}|g" \
		    -e "s|@ARGS_DEBUG@|${ARGS_DEBUG:-verbose}|g" \
		    -e "s|@ARGS_RAM@|${ARGS_RAM:-quiet ram}|g" \
		    -e "s|@ARGS_RAMDEBUG@|${ARGS_RAMDEBUG:-verbose ram}|g" \
		    -i "$f"
	done

	rm -f "$OUTPUT"
	xorriso -as mkisofs \
		-iso-level 3 -full-iso9660-filenames -J -joliet-long -r \
		-volid "$LABEL" \
		-isohybrid-mbr "$TMP/syslinux-$SYSLINUX_VER/bios/mbr/isohdpfx.bin" \
		-c isolinux/boot.cat \
		-b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table \
		-eltorito-alt-boot \
		-e boot/efiboot.img -no-emul-boot -isohybrid-gpt-basdat \
		-o "$OUTPUT" "$LIVE" || die "xorriso failed"

	[ -s "$OUTPUT" ] || die "xorriso produced no ISO"
	ok "ISO: $OUTPUT ($(du -h "$OUTPUT" | awk '{print $1}'))"
}

# ------------------------------------------------------------------ main ----
step_run check     do_check     || exit 1
if [ -z "${KVER:-}" ]; then
	KVER=$(kernel_ver) || exit 1
	KERNEL=$(kernel_image "$KVER") || die "no kernel image"
	DISTRONAME=$(distro_name)
	GRUBDIR=$(grub_dir) || die "no grub modules"
fi

step_run prepare   do_prepare   || exit 1
step_run overlay   do_overlay   || exit 1
step_run squashfs  do_squashfs  || exit 1
step_run initramfs do_initramfs || exit 1
step_run efi       do_efi       || exit 1
step_run syslinux  do_syslinux  || exit 1
step_run iso       do_iso       || exit 1

if [ "$KEEP" = 0 ]; then
	rm -rf "$TMP/syslinux-$SYSLINUX_VER"
fi
umount_all

printf '\n'
ok "bootable hybrid ISO ready"
printf '  file : %s\n' "$OUTPUT"
printf '  size : %s\n' "$(du -h "$OUTPUT" | awk '{print $1}')"
printf '  test : qemu-system-x86_64 -m 2048 -enable-kvm -cdrom %s\n' "$OUTPUT"
printf '  uefi : qemu-system-x86_64 -m 2048 -enable-kvm -bios /usr/share/OVMF/OVMF_CODE.fd -cdrom %s\n' "$OUTPUT"
exit 0
