#!/bin/sh -e
#
# lfs-scripts bootstrap - builds the base Linux system described by
# "Linux From Scratch (w/Pacman)" with the SysVinit bootscripts, using the
# package versions of the current LFS development book.
#
#   host [--install]  check (and install) the host build tools
#   disk <dev>  partition and format a disk, then mount it at $LFS.  This
#               ERASES the disk; see disk.sh (root).
#   umount      unmount $LFS/boot/efi and $LFS
#   layout      create the FHS directory layout at $LFS (root)
#   1  build the temporary toolchain      (chapters 5 and 6, regular user)
#   2  build the base system with pacman  (chapters 7 and 8, root)
#   3  rebuild the base system            (chapter 8 packages, root)
#   4  compress the finished base system
#   k  build the Linux kernel             (root, inside the finished system)
#   iso [file.iso]  build the hybrid BIOS/UEFI install ISO (root)
#
# The host stage reads deps.sh next to this script.  That file lists the tools
# the base needs and ../scripts/host-deps.sh maps them to the package names of
# the host's package manager, so it works on apt, dnf, pacman, zypper, apk,
# xbps, emerge, slapt-get, eopkg and nix.  Gentoo is covered: it has no
# dpkg-dev package (dpkg is app-arch/dpkg), and the dpkg tools are not needed
# for this tree anyway.
#
# The scripts in ./steps are generated from the book; the recipes in ./pkgs
# are the book's PKGBUILDs.  See README.md.
#

export LC_ALL=C
export LANG=C
umask 022

HERE=$(cd "$(dirname "$0")" && pwd)
LFS=${LFS:-/mnt/lfs}
SOURCES=$LFS/sources
STEPS=$HERE/steps
SRC_LIST=$HERE/files/sources.list

# Kernel to build.
#
# The default is the newest stable release on kernel.org.  A first release in
# a series is named "7.4", never "7.4.0", so KERNEL=7.4.0 is shortened to 7.4
# and downloads the same tarball.  Release candidates live in v7.x/testing:
# KERNEL=7.4-rc6 builds the current mainline snapshot.
#
# At the time of writing 7.4.0 does not exist: 7.4-rc6 is mainline and 7.3.8 is
# the newest stable, so 7.3.8 stays the default until 7.4 is released.
KERNEL=${KERNEL:-7.3.8}
case $KERNEL in
	[0-9]*.[0-9]*.0) KERNEL=${KERNEL%.0} ;;
esac
case $KERNEL in
	*-rc*)
		KERNEL_URL="https://www.kernel.org/pub/linux/kernel/v${KERNEL%%.*}.x/testing/linux-$KERNEL.tar.xz"
		;;
	*)
		KERNEL_URL="https://www.kernel.org/pub/linux/kernel/v${KERNEL%%.*}.x/linux-$KERNEL.tar.xz"
		;;
esac

export LFS
export LFS_TGT=x86_64-lfs-linux-gnu
export MAKEFLAGS="-j$(nproc 2>/dev/null || echo 4)"
export PATH=$LFS/tools/bin:$PATH
MAKEFLAGS_J=$MAKEFLAGS

die() { echo "lfs-scripts: $*" >&2; exit 1; }
need_root() { [ "$(id -u)" = 0 ] || die "$1 must run as root"; }
need_user() { [ "$(id -u)" != 0 ] || die "$1 must not run as root"; }

# Network helpers shared with the apt and blfs trees: retries, resume, Wi-Fi
# power saving off and link recovery, so a dropped link pauses a download
# instead of ending it.
NET_LIB=${NET_LIB:-$HERE/../scripts/net.sh}
if [ -f "$NET_LIB" ]; then
	. "$NET_LIB"
fi

# _dl <dest> <url> - one download with the shared helper, curl alone as the
# fallback when scripts/net.sh is not next to this tree.
_dl() {
	if command -v net_download >/dev/null 2>&1; then
		net_download "$2" "$1"
	else
		curl -fL --retry 3 --connect-timeout 20 -o "$1" "$2"
	fi
}

# ------------------------------------------------------------------ sources --
_download() {
	[ -d "$SOURCES" ] || mkdir -p "$SOURCES"
	echo "Downloading sources into $SOURCES"
	grep -v '^#' "$SRC_LIST" | while read -r md5 file url; do
		[ -n "$url" ] || continue
		[ -f "$SOURCES/$file" ] && continue
		echo "  $file"
		_dl "$SOURCES/$file" "$url" || die "download failed: $url"
		if [ "$md5" != "-" ]; then
			echo "$md5  $SOURCES/$file" | md5sum -c - >/dev/null || \
				die "md5 mismatch: $file"
		fi
	done
	if [ ! -f "$SOURCES/linux-$KERNEL.tar.xz" ]; then
		echo "  linux-$KERNEL.tar.xz"
		_dl "$SOURCES/linux-$KERNEL.tar.xz" "$KERNEL_URL" || \
			die "download failed: $KERNEL_URL"
	fi
}

# Source archive for a build step, e.g. m4 -> m4-1.4.21.tar.xz
_tarball() {
	case $1 in
		binutils-pass1|binutils-pass2) ls "$SOURCES"/binutils-*.tar.* 2>/dev/null | head -n1 ;;
		gcc-pass1|gcc-pass2|libstdc++) ls "$SOURCES"/gcc-*.tar.* 2>/dev/null | head -n1 ;;
		linux-headers) echo "$SOURCES/linux-$KERNEL.tar.xz" ;;
		*) ls "$SOURCES/$1"-*.tar.* 2>/dev/null | head -n1 ;;
	esac
}

_unpack() {
	tar=$1
	[ -f "$tar" ] || die "missing source: $tar"
	dir=$(tar -tf "$tar" | head -n1 | cut -d/ -f1)
	[ -d "$SOURCES/$dir" ] || tar -xf "$tar" -C "$SOURCES"
	echo "$dir"
}

_chroot() {
	chroot "$LFS" /usr/bin/env -i \
		HOME=/root TERM=dumb PS1='(lfs chroot) # ' \
		PATH=/usr/bin:/usr/sbin MAKEFLAGS="$MAKEFLAGS_J" \
		/bin/sh -e -c "$1"
}

# ------------------------------------------------------------- toolchain ----
_toolchain() {
	need_user "stage 1"
	_download
	[ -d "$LFS/tools" ] || mkdir -p "$LFS/tools"
	for chap in chapter05 chapter06; do
		while read -r name; do
			[ -n "$name" ] || continue
			step=$STEPS/$chap/$name.sh
			[ -f "$step" ] || continue
			tar=$(_tarball "$name")
			[ -n "$tar" ] || { echo "skip $name (no source archive)"; continue; }
			dir=$(_unpack "$tar")
			echo "==> $name"
			(cd "$SOURCES/$dir" && sh "$step")
		done < "$STEPS/$chap.order"
	done
	echo
	echo "temporary toolchain complete"
}

# ------------------------------------------------------------ base system ---
_mountfs() {
	[ -d "$LFS/dev" ] || mkdir -p "$LFS/dev"
	mountpoint -q "$LFS/dev" || mount --bind /dev "$LFS/dev"
	mountpoint -q "$LFS/proc" || mount -t proc proc "$LFS/proc"
	mountpoint -q "$LFS/sys" || mount -t sysfs sysfs "$LFS/sys"
	mountpoint -q "$LFS/run" || mount -t tmpfs tmpfs "$LFS/run"
}

_umountfs() {
	for m in run sys proc dev; do
		mountpoint -q "$LFS/$m" && umount "$LFS/$m"
	done
	true
}

# Copy the driver and the SysVinit/pacman helpers into the new system.
_seed_target() {
	mkdir -p "$LFS/sources/lfs-scripts"
	cp -a "$HERE/steps" "$HERE/pkgs" "$HERE/files" "$LFS/sources/lfs-scripts/"
	install -m755 "$HERE/files/mkpkg" "$LFS/usr/bin/mkpkg"
}

_install_pkgs() {
	list=$1
	while read -r name; do
		[ -n "$name" ] || continue
		[ -f "$LFS/sources/lfs-scripts/pkgs/$name/PKGBUILD" ] || \
			{ echo "skip $name (no PKGBUILD)"; continue; }
		echo "==> $name"
		_chroot "mkpkg /sources/lfs-scripts/pkgs/$name"
	done < "$list"
}

_base() {
	need_root "stage 2"
	[ -d "$SOURCES" ] || die "run '$0 sources' first"
	_mountfs
	_seed_target

	echo "==> chapter 7: filesystem"
	for name in changingowner kernfs creatingdirs createfiles; do
		step=$STEPS/chapter07/$name.sh
		[ -f "$step" ] && (cd "$LFS/sources" && sh "$step")
	done

	echo "==> chapter 7: temporary tools in chroot"
	while read -r name; do
		case $name in
			''|chroot|changingowner|kernfs|creatingdirs|createfiles) continue ;;
		esac
		step=$STEPS/chapter07/$name.sh
		echo "==> $name"
		if [ ! -f "$step" ]; then
			# No plain commands in the book: build it as a PKGBUILD.
			# This works because pacman is installed earlier in chapter 7.
			_chroot "mkpkg /sources/lfs-scripts/pkgs/$name"
			continue
		fi
		tar=$(_tarball "$name")
		[ -n "$tar" ] || { echo "skip $name (no source archive)"; continue; }
		dir=$(_unpack "$tar")
		_chroot "cd /sources/$dir && sh /sources/lfs-scripts/steps/chapter07/$name.sh"
	done < "$STEPS/chapter07.order"

	echo "==> chapter 8: basic system software"
	_install_pkgs "$STEPS/chapter08.order"

	echo "==> chapter 9: SysVinit and the LFS bootscripts"
	_install_pkgs "$STEPS/chapter09.order"

	_umountfs
	echo
	echo "base system build complete"
}

_rebuild() {
	need_root "stage 3"
	_mountfs
	echo "==> rebuilding chapter 8 with the system's own toolchain"
	_install_pkgs "$STEPS/chapter08.order"
	_umountfs
	echo "rebuild complete"
}

_compress() {
	out=${1:-$PWD/lfs-rootfs.tar.xz}
	(cd "$LFS" && XZ_DEFAULTS='-T0' tar \
		--exclude='./sources' \
		--exclude='./tools' \
		--exclude='./tmp/*' \
		--exclude='./dev/*' \
		--exclude='./sys/*' \
		--exclude='./proc/*' \
		--exclude='./run/*' \
		-cvJpf "$out" .)
	echo "base rootfs: $out"
}

_kernel() {
	need_root "kernel stage"
	[ -f "$SOURCES/linux-$KERNEL.tar.xz" ] || _download
	dir=linux-$KERNEL
	[ -d "$LFS/sources/$dir" ] || tar -xf "$SOURCES/$dir.tar.xz" -C "$LFS/sources"
	_mountfs
	_chroot "cd /sources/$dir && make defconfig && make && make modules_install && \
		cp -v arch/x86/boot/bzImage /boot/vmlinuz-$KERNEL && \
		cp -v System.map /boot/System.map-$KERNEL && cp -v .config /boot/config-$KERNEL"
	# Build the initramfs when dracut is already in the target.  It is not in a
	# bare base system, so this is skipped there; run "blfs.sh kernel" and then
	# "blfs.sh initramfs" after the base build.
	if [ -x "$LFS/usr/lib/stormfs/initramfs.sh" ]; then
		echo "==> initramfs"
		_chroot "/usr/lib/stormfs/initramfs.sh" || echo "initramfs failed; run 'blfs.sh initramfs' later"
	fi
	_umountfs
	echo "kernel $KERNEL installed in $LFS/boot"
}

# ------------------------------------------------------------------ iso -----
# The ISO comes from blfs-scripts/iso/mkiso.sh: it packs the finished system
# into a squashfs and adds a live initramfs, a GRUB EFI image and isolinux.
# It needs the host tools xorriso, mksquashfs, grub-mkimage and mtools, and
# root.  Its steps are recorded, so running this again resumes the build.
_iso() {
	out=${1:-}
	mk=$HERE/../blfs-scripts/iso/mkiso.sh
	[ -f "$mk" ] || die "blfs-scripts/iso/mkiso.sh not found next to lfs-scripts/"
	need_root "the ISO build"
	if [ -n "$out" ]; then
		sh "$mk" --rootfs "$LFS" --output "$out"
	else
		sh "$mk" --rootfs "$LFS"
	fi
}

case ${1:-} in
	host)
		shift
		. "$HERE/deps.sh"
		deps_report
		deps_check "$@"
		;;
	disk) shift; sh "$HERE/disk.sh" "$@" ;;
	umount) sh "$HERE/disk.sh" umount ;;
	layout) shift; sh "$HERE/layout.sh" "$@" ;;
	net)
		command -v net_summary >/dev/null 2>&1 || die "scripts/net.sh not found"
		net_prepare
		net_summary
		;;
	sources) _download ;;
	1) _toolchain ;;
	2) _base ;;
	3) _rebuild ;;
	4) _compress "$2" ;;
	k|kernel) _kernel ;;
	iso) shift; _iso "$@" ;;
	*)
		cat <<EOF
usage: $0 <stage>

  host [--install]  check (and install) the host build tools
  disk <dev> [--bios] [--dry-run] [--yes]
            partition and format a disk, then mount it at $LFS (ERASES it;
            GPT with a 512 MiB EFI partition by default, --bios for MBR)
  umount    unmount \$LFS/boot/efi and \$LFS
  layout    create the FHS directory layout at $LFS (root)
  net       check the network, turn off Wi-Fi power saving
  sources   download and verify every package of the book
  1         build the temporary toolchain      (regular user)
  2         build the base system with pacman  (root)
  3         rebuild the base system            (root)
  4 [file]  compress the base system
  kernel    build Linux $KERNEL              (root)
  iso [f]   build the hybrid BIOS/UEFI ISO   (root; uses blfs-scripts/iso/mkiso.sh)

Environment: LFS (default $LFS), KERNEL (default $KERNEL)
EOF
		;;
esac
exit 0
