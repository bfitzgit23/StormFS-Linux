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
#   net         check the network, turn Wi-Fi power saving off
#   sources     download and verify every source of the book
#   user        create the lfs user and give it the sources (root)
#   install [--archive FILE]  base install; with an archive, restore then
#               finish chapter 9, the kernel and the system files
#   1  build the temporary toolchain      (chapters 5 and 6, as lfs)
#   2  build the base system with pacman  (chapters 7 and 8, root)
#   3  rebuild the base system            (chapter 8 packages, root)
#   4  compress the finished base system
#   k  build the Linux kernel             (root, inside the finished system)
#   config [args]   /etc/inittab, hostname, hosts, shells, network (root)
#   restore <file>  unpack a lfs-rootfs.tar.xz into an empty $LFS (root)
#   boot [args]     /etc/fstab and GRUB: install and grub.cfg (root)
#   iso [file.iso]  build the hybrid BIOS/UEFI install ISO (root)
#
# The plumbing lives in lib/common.sh, the same split as apt-scripts/lib and
# blfs-scripts/lib: this file keeps the stages and the order they run in.  The
# helpers there are the paths, die/need_*, the shared network file
# ../scripts/net.sh, the download and unpack helpers, the chroot and the mount
# helpers.  See README.md.
#
# The host stage reads deps.sh next to this script.  That file lists the tools
# the base needs and ../scripts/host-deps.sh maps them to the package names of
# the host's package manager, so it works on apt, dnf, pacman, zypper, apk,
# xbps, emerge, slapt-get, eopkg and nix.  Gentoo is covered: it has no
# dpkg-dev package (dpkg is app-arch/dpkg), and the dpkg tools are not needed
# for this tree anyway.
#
# The scripts in ./steps are generated from the book; the recipes in ./pkgs
# are the book's PKGBUILDs.

export LC_ALL=C
export LANG=C
umask 022

HERE=$(cd "$(dirname "$0")" && pwd)
LFS=${LFS:-/mnt/lfs}
export LFS

# Kernel to build.
#
# The default is the newest stable release on kernel.org.  A first release in
# a series is named "7.4", never "7.4.0", so KERNEL=7.4.0 is shortened to 7.4
# and downloads the same tarball.  Release candidates live in v7.x/testing:
# KERNEL=7.4-rc6 builds the current mainline snapshot.
#
# There is no 7.4.0 tarball yet: mainline is 7.4-rc6 and 7.3.8 is the newest
# stable.  The default is therefore 7.4-rc6, the 7.4 code as it stands today.
# KERNEL=7.3.8 builds the stable release, and KERNEL=7.4.0 starts working on
# the day 7.4 is tagged.
#
# Release candidates are not on the kernel.org mirror.  git.kernel.org serves
# them as a snapshot tar.gz, so KERNEL_EXT follows the URL.  The other
# releases come from the mirror as tar.xz.
KERNEL=${KERNEL:-7.4-rc6}
case $KERNEL in
	[0-9]*.[0-9]*.0) KERNEL=${KERNEL%.0} ;;
esac
case $KERNEL in
	*-rc*)
		KERNEL_URL="https://git.kernel.org/torvalds/t/linux-$KERNEL.tar.gz"
		KERNEL_EXT=tar.gz
		;;
	*)
		KERNEL_URL="https://www.kernel.org/pub/linux/kernel/v${KERNEL%%.*}.x/linux-$KERNEL.tar.xz"
		KERNEL_EXT=tar.xz
		;;
esac

export LFS_TGT=x86_64-lfs-linux-gnu
export MAKEFLAGS="-j$(nproc 2>/dev/null || echo 4)"
export PATH=$LFS/tools/bin:$PATH
MAKEFLAGS_J=$MAKEFLAGS

# The plumbing: paths, output, network, downloads, chroot and mounts.
LFS_SCRIPTS_DIR=$HERE
export LFS_SCRIPTS_DIR
. "$HERE/lib/common.sh"

# ------------------------------------------------------------- toolchain ----
# Chapters 5 and 6 run as the lfs user of chapter 4, never as root.  As root
# the stage first creates that user and hands it the sources; as lfs it runs
# in place.
_toolchain() {
	if [ "$(id -u)" = 0 ]; then
		# Chapters 5 and 6 install into the target, so the FHS tree has to be
		# there first; without it glibc stops at `ln ... /mnt/lfs/lib64`.
		if [ ! -d "$LFS/usr/bin" ]; then
			echo "==> layout (the target has no FHS tree yet)"
			sh "$LFS_ROOT/layout.sh" || die "layout failed"
		fi
		# An older glibc step ran install-tools/mkheaders, which leaves a
		# partial include-fixed/limits.h.  With it in the include path the
		# cross gcc reports MB_LEN_MAX 1, and m4 stops at "Assumed value of
		# MB_LEN_MAX wrong".  gcc-pass1's own limits.h is the full one.
		for _f in "$LFS"/tools/lib/gcc/*/*/include-fixed/limits.h; do
			[ -f "$_f" ] || continue
			echo "removing $_f (breaks MB_LEN_MAX; left by the old mkheaders step)"
			rm -f "$_f"
		done
		_make_lfs_user
	else
		[ "$(id -un)" = lfs ] ||
			die "stage 1 builds as lfs; run 'sudo $0 user' first, or run stage 1 as lfs"
	fi
	_download
	if [ "$(id -u)" = 0 ]; then
		# _download writes as root; lfs has to unpack and build there.
		chown -R lfs:lfs "$SOURCES" || die "cannot give $SOURCES to lfs"
	fi
	[ -d "$LFS/tools" ] || mkdir -p "$LFS/tools"
	# A stage that dies mid-package must not leave the watcher behind.
	# Never "kill 0": with no watcher left that would signal the whole
	# process group, sudo and the terminal included.
	trap '[ -z "${_wpid:-}" ] || kill "$_wpid" 2>/dev/null' EXIT INT TERM
	for chap in chapter05 chapter06; do
		while read -r name; do
			[ -n "$name" ] || continue
			step=$STEPS/$chap/$name.sh
			[ -f "$step" ] || continue
			tar=$(_tarball "$name")
			[ -n "$tar" ] || { echo "skip $name (no source archive)"; continue; }
			dir=$(_tar_root "$tar")
			if [ -n "${LFS_ONE:-}" ] && [ "$LFS_ONE" != "$name" ]; then
				continue
			fi
			# Autoresume: a step that finished in an earlier run, with the
			# same script, is not built again.
			if [ -z "${LFS_ONE:-}" ] && _resume_on && _state_done 1 "$name" "$step"; then
				echo "skip $name (done in an earlier run; AUTORESUME=0 builds it again)"
				continue
			fi
			echo "==> $name"
			# Always a fresh tree.  A re-run must not reuse one: linux-headers
			# leaves generated files in usr/include, and gcc moves mpfr, gmp and
			# mpc inside its own tree.  `make mrproper` in such a tree stops at
			# "usr/include/Makefile: No such file or directory".
			[ -n "$dir" ] || die "$name: cannot read the top directory of $tar"
			_as_lfs "cd '$SOURCES' && rm -rf '$dir' && tar -xf '$tar'" ||
				die "$name: unpack as lfs failed"
			# The output goes to the screen and to a log.  `set +e` around the
			# pipeline lets the marker line be written, so a failure is seen
			# even though tee is the last command and exits 0.
			_reset_step_dirs "$step" "$SOURCES/$dir"
			_log=$SOURCES/logs/$name.log
			_to=
			case ${STEP_TIMEOUT:-0} in
				0|'') ;;
				*) command -v timeout >/dev/null 2>&1 &&
					_to="timeout -k 30 $((STEP_TIMEOUT * 60))" ;;
			esac
			_watch "$name" "$_log" &
			_wpid=$!
			_as_lfs "mkdir -p '$SOURCES/logs' && cd '$SOURCES/$dir' && set +e && { $_to sh '$step' 2>&1; echo \"__EXIT__ \$?\"; } | tee '$_log'; set -e" || true
			kill "$_wpid" 2>/dev/null || true
			wait "$_wpid" 2>/dev/null || true
			_wpid=
			_rc=$(sed -n 's/^__EXIT__ //p' "$_log" 2>/dev/null | tail -n 1)
			if [ "$_rc" != 0 ]; then
				echo "--- last 20 lines of $name ---" >&2
				tail -n 20 "$_log" >&2 || true
				_state_failed 1 "$name" "${_rc:-unknown}"
				if _keep_going; then
					_fail_add "$name"
					continue
				fi
				die "$name: the build step failed with status ${_rc:-unknown} (log: $_log); resume with: LFS_ONE=$name $0 1"
			fi
			_state_mark 1 "$name" "$step"
		done < "$STEPS/$chap.order"
	done
	echo
	_fail_report || die "stage 1 stopped with steps not finished (see above)"
	echo "temporary toolchain complete"
}

# ------------------------------------------------------------- lfs user -----
# The book's chapter 4: a group and a user called lfs, with a home, that owns
# $LFS/sources and $LFS/tools.  Stage 1 creates it too, so this stage is for
# setting it up before anything else or checking it afterwards.
_user() {
	need_root "the user stage"
	_make_lfs_user
	id lfs
}

# ------------------------------------------------------------ base system ---
_base() {
	need_root "stage 2"
	[ -d "$SOURCES" ] || die "run '$0 sources' first"
	# Repair first, then chown.  layout.sh is idempotent, and its link repair
	# is what makes an existing target usable: a /lib or /sbin directory left
	# by an older run makes /lib64/ld-linux-x86-64.so.2 point at nothing, and
	# then every chapter 7 step stops with "failed to run /usr/bin/env: No such
	# file or directory".  It moves what those directories hold into usr/ and
	# makes the merged-/usr links.
	echo "==> layout (repairing the target tree)"
	sh "$LFS_ROOT/layout.sh" || die "layout repair failed"
	# The chroot runs the target's own binaries, so its loader must be
	# reachable.  The glibc step writes this link; make it again when a target
	# has lost it, and stop with a clear line when it still does not resolve.
	_ld=lib64/ld-linux-x86-64.so.2
	if [ -e "$LFS/usr/lib/ld-linux-x86-64.so.2" ] && [ ! -e "$LFS/$_ld" ]; then
		echo "==> repair: $_ld does not resolve, linking it again"
		mkdir -p "$LFS/lib64"
		ln -sfv ../lib/ld-linux-x86-64.so.2 "$LFS/$_ld" || true
	fi
	if [ -e "$LFS/usr/lib/ld-linux-x86-64.so.2" ] && [ ! -e "$LFS/$_ld" ]; then
		die "$LFS/$_ld does not resolve, so the chroot cannot start; check $LFS/lib and $LFS/lib64"
	fi
	# The book's changingowner step, which the generated chapter07 order skips:
	# chapters 5 and 6 wrote into /usr, /lib64, /bin and the like as lfs, and
	# the chroot wants them owned by root.
	for _d in usr lib lib64 bin sbin etc var; do
		[ -e "$LFS/$_d" ] && chown -R root:root "$LFS/$_d"
	done
	_mountfs
	_seed_target

	# LFS_ONE builds one chapter 8 or 9 package: skip the chapter 7 part.
	if [ -z "${LFS_ONE:-}" ]; then
	echo "==> chapter 7: filesystem"
	for name in changingowner kernfs creatingdirs createfiles; do
		step=$STEPS/chapter07/$name.sh
		[ -f "$step" ] && (cd "$SOURCES" && sh "$step")
	done

	echo "==> chapter 7: temporary tools in chroot"
	while read -r name; do
		case $name in
			''|chroot|changingowner|kernfs|creatingdirs|createfiles) continue ;;
		esac
		if [ -n "${LFS_ONE:-}" ] && [ "$LFS_ONE" != "$name" ]; then
			continue
		fi
		step=$STEPS/chapter07/$name.sh
		if [ ! -f "$step" ]; then
			_pk=$(_pkgfile "$name")
			if [ -z "${LFS_ONE:-}" ] && _resume_on && _state_done 7 "$name" "$_pk"; then
				echo "skip $name (done in an earlier run; AUTORESUME=0 builds it again)"
				continue
			fi
			echo "==> $name"
			# No plain commands in the book: build it as a PKGBUILD.
			# This works because pacman is installed earlier in chapter 7.
			if _chroot "mkpkg /sources/lfs-scripts/pkgs/$name"; then
				_state_mark 7 "$name" "$_pk"
			elif _keep_going; then
				_state_failed 7 "$name" 1
				_fail_add "$name"
			else
				die "$name: mkpkg failed"
			fi
			continue
		fi
		if [ -z "${LFS_ONE:-}" ] && _resume_on && _state_done 7 "$name" "$step"; then
			echo "skip $name (done in an earlier run; AUTORESUME=0 builds it again)"
			continue
		fi
		echo "==> $name"
		tar=$(_tarball "$name")
		[ -n "$tar" ] || { echo "skip $name (no source archive)"; continue; }
		dir=$(_unpack "$tar")
		_reset_step_dirs "$step" "$SOURCES/$dir"
		if _chroot "cd /sources/$dir && sh /sources/lfs-scripts/steps/chapter07/$name.sh"; then
			_state_mark 7 "$name" "$step"
		elif _keep_going; then
			_state_failed 7 "$name" 1
			_fail_add "$name"
		else
			die "$name: the chapter 7 step failed; run '$0 2 $name' to build it again"
		fi
		done < "$STEPS/chapter07.order"
	fi

	echo "==> chapter 8: basic system software"
	_PKG_STAGE=2
	_install_pkgs "$STEPS/chapter08.order"

	echo "==> chapter 9: SysVinit and the LFS bootscripts"
	_install_pkgs "$STEPS/chapter09.order"

	_umountfs
	echo
	_fail_report || die "stage 2 stopped with packages not finished (see above)"
	echo "base system build complete"
}

# ------------------------------------------------------------ chapter 9 ------
# udev and the SysV bootscripts as packages, then the files they read.  It is
# the last part of the book, and after a restore it is the only part missing.
# _seed_target puts steps/ and pkgs/ in /sources, which mkpkg needs.
_chap9() {
	need_root "chapter 9"
	[ -d "$LFS/usr/bin" ] || die "$LFS has no base system yet"
	_mountfs
	_seed_target
	echo "==> chapter 9: udev and the bootscripts"
	# Chapter 8 installs udev, so a restore already has it; the bootscripts
	# are the package that is usually missing.  Skip what the db knows.
	_PKG_STAGE=9
	_install_pkgs "$STEPS/chapter09.order" --skip-installed
	_umountfs
	_fail_report || die "chapter 9 stopped with packages not finished (see above)"
	_config
}

_rebuild() {
	need_root "stage 3"
	_mountfs
	echo "==> rebuilding chapter 8 with the system's own toolchain"
	_PKG_STAGE=3
	_install_pkgs "$STEPS/chapter08.order"
	_umountfs
	_fail_report || die "stage 3 stopped with packages not finished (see above)"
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
	[ -f "$SOURCES/linux-$KERNEL.$KERNEL_EXT" ] || _download
	dir=linux-$KERNEL
	[ -d "$LFS/sources/$dir" ] || tar -xf "$SOURCES/$dir.$KERNEL_EXT" -C "$LFS/sources"
	_mountfs
	# The generic seed config ships in files/ and _seed_target puts it in
	# /sources/lfs-scripts/files/.  olddefconfig adapts it to KERNEL, so the
	# same file works for 7.4-rc6 and for a 7.4 release.  A target that has no
	# seed file (kernel stage before the base) still gets a bootable defconfig.
	_chroot "cd /sources/$dir && \
		if [ -s .config ]; then \
			echo 'keeping the .config that is already here' && \
			make olddefconfig; \
		elif [ -f /sources/lfs-scripts/files/kernel-config-x86_64 ]; then \
			cp -v /sources/lfs-scripts/files/kernel-config-x86_64 .config && \
			make olddefconfig; \
		else \
			echo 'no seed config in the target; using make defconfig' && \
			make defconfig; \
		fi && \
		make && make modules_install && \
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
	mk=$LFS_ROOT/../blfs-scripts/iso/mkiso.sh
	[ -f "$mk" ] || die "blfs-scripts/iso/mkiso.sh not found next to lfs-scripts/"
	need_root "the ISO build"
	if [ -n "$out" ]; then
		sh "$mk" --rootfs "$LFS" --output "$out"
	else
		sh "$mk" --rootfs "$LFS"
	fi
}

# --------------------------------------------------------------- restore ----
# Unpack a lfs-rootfs.tar.xz from stage 4 into the target.  The archive holds
# paths relative to /, so it goes straight into $LFS.
_restore() {
	need_root "the restore stage"
	file=
	_force=0
	_clean=0
	for _a in "$@"; do
		case $_a in
			--force) _force=1 ;;
			--clean) _clean=1 ;;
			-*) die "unknown flag: $_a" ;;
			*) [ -n "$file" ] && die "one archive at a time"
			   file=$_a ;;
		esac
	done
	[ -n "$file" ] || die "usage: $0 restore <file.tar.xz> [--clean] [--force]"
	[ -f "$file" ] || die "$file not found"
	if command -v mountpoint >/dev/null 2>&1; then
		mountpoint -q "$LFS" || die "$LFS is not mounted"
	fi
	_busy=$(ls -A "$LFS" 2>/dev/null | grep -v -e '^sources$' -e '^lost\+found$' -e '^dev$' -e '^proc$' -e '^sys$' -e '^run$' -e '^tmp$' | head -n 1)
	if [ -n "$_busy" ]; then
		if [ "$_force" = 1 ]; then
			echo "unpacking over the existing entries (--force)"
		elif [ "$_clean" = 1 ]; then
			_clean_leftovers || die "$LFS holds something this stage does not remove; look at it, then use --force"
		else
			die "$LFS is not empty (found $_busy); pass --clean to remove the leftovers of an aborted build, or --force"
		fi
	fi
	case $file in
		*.tar.xz)  tar -xJpf "$file" -C "$LFS" ;;
		*.tar.gz|*.tgz) tar -xzpf "$file" -C "$LFS" ;;
		*.tar.bz2) tar -xjpf "$file" -C "$LFS" ;;
		*.tar.zst) tar --zstd -xpf "$file" -C "$LFS" ;;
		*.tar)     tar -xpf "$file" -C "$LFS" ;;
		*)         die "unknown archive type: $file" ;;
	esac || die "unpack failed: $file"
	echo "restored $file into $LFS"
}

# ---------------------------------------------------------- bootloader ------
# /etc/fstab and GRUB.  boot.sh holds the steps and its own root check, so
# "boot --help" and "boot --dry-run" still work without root.
_boot() {
	sh "$LFS_ROOT/boot.sh" "$@"
}

# ------------------------------------------------------------- system files -
# /etc/inittab, hostname, hosts, shells and the network file: config.sh holds
# the content.
_config() {
	sh "$LFS_ROOT/config.sh" "$@"
}

# --------------------------------------------------- automated install ------
# Everything from a mounted, empty target to a bootable kernel: layout, the
# lfs user, the sources, the toolchain, the base system and the kernel.  Each
# stage needs the one before it, so the first failure stops the run.
_install() {
	need_root "the automated install"
	_archive=
	while [ $# -gt 0 ]; do
		case $1 in
			--archive)
				_archive=${2:-}
				[ -n "$_archive" ] || die "--archive needs a file"
				shift 2
				;;
			*) die "unknown argument: $1 (usage: $0 install [--archive FILE])" ;;
		esac
	done
	[ -d "$LFS" ] || die "$LFS does not exist; run the disk stage first"
	if command -v mountpoint >/dev/null 2>&1; then
		mountpoint -q "$LFS" || die "$LFS is not mounted; run the disk stage first"
	elif [ -r /proc/mounts ] && ! grep -q " $LFS " /proc/mounts; then
		die "$LFS is not mounted; run the disk stage first"
	fi
	if [ -n "$_archive" ]; then
		# From a stage-4 archive: no toolchain and no base build.  Chapter 9
		# and the kernel are the parts the archive may not have.
		# A disk where stage 1 was aborted holds tools/, boot/ and not much
		# else; --clean removes exactly those and says what it removed.
		_restore "$_archive" --clean
		_chap9
		[ -n "$(ls "$LFS"/boot/vmlinuz-* 2>/dev/null | head -n 1)" ] || _kernel
	else
		[ -d "$LFS/usr/bin" ] || sh "$LFS_ROOT/layout.sh"
		_user
		_download
		_toolchain
		_base
		_kernel
		_config
	fi
	echo
	# GRUB writes the boot sector and NVRAM, so it asks even here.
	printf 'install the bootloader and write /etc/fstab now? [y/N] '
	read -r _ans || _ans=n
	case $_ans in
		y|Y|yes|YES) _boot --yes ;;
		*) echo "bootloader skipped; run '$0 boot' when the target is ready" ;;
	esac
	echo
	echo "base install complete"
	echo "next: the desktop: ../blfs-scripts/blfs.sh"
}

case ${1:-} in
	host)
		shift
		. "$LFS_ROOT/deps.sh"
		deps_report
		deps_check "$@"
		;;
	disk) shift; sh "$LFS_ROOT/disk.sh" "$@" ;;
	umount) sh "$LFS_ROOT/disk.sh" umount ;;
	layout) shift; sh "$LFS_ROOT/layout.sh" "$@" ;;
	net)
		command -v net_summary >/dev/null 2>&1 || die "scripts/net.sh not found"
		net_prepare
		net_summary
		;;
	sources) _download ;;
	user) _user ;;
	install|all) _install ;;
	1)
		shift
		LFS_ONE=${1:-}
		export LFS_ONE
		_toolchain
		;;
	2)
		shift
		LFS_ONE=${1:-}
		export LFS_ONE
		_base
		;;
	3)
		shift
		LFS_ONE=${1:-}
		export LFS_ONE
		_rebuild
		;;
	4) _compress "$2" ;;
	k|kernel) _kernel ;;
	boot|bootloader) shift; _boot "$@" ;;
	config) shift; _config "$@" ;;
	9|chap9) shift; _chap9 "$@" ;;
	restore) shift; _restore "$@" ;;
	iso) shift; _iso "$@" ;;
	*)
		cat <<EOF
usage: $0 <stage>

  host [--install]  check (and install) the host build tools
  disk <dev> [--bios] [--dry-run] [--yes]
            partition and format a disk, then mount it at $LFS (ERASES it;
            GPT with a 512 MiB EFI partition by default, --bios for MBR)
  umount    unmount \$LFS/boot/efi and \$LFS
  layout    create the FHS directory layout at \$LFS (root)
  net       check the network, turn off Wi-Fi power saving
  sources   download and verify every package of the book
  user      create the lfs user and give it $LFS/sources and $LFS/tools (root)
  install [--archive f]  layout, user, sources, 1, 2, kernel, boot; or restore f,
            finish chapter 9, the kernel and the files, then boot (root)
  9 | chap9  udev, the bootscripts and the system files (root)
  1 [pkg]   build the temporary toolchain, or one package (as lfs; root switches)
  2 [pkg]   build the base system with pacman, or one package (root)
  3 [pkg]   rebuild the base system, or one package       (root)
  4 [file]  compress the base system
  kernel    build Linux $KERNEL              (root)
  config    /etc/inittab, hostname, hosts, shells and network (root)
  restore   unpack a lfs-rootfs.tar.xz into an empty $LFS (root)
  boot      /etc/fstab and GRUB, then grub.cfg (root; see boot.sh --help)
  iso [f]   build the hybrid BIOS/UEFI ISO   (root; uses blfs-scripts/iso/mkiso.sh)

Environment: LFS (default $LFS), KERNEL (default $KERNEL)
             AUTORESUME=0  build finished steps again (default: skip them)
             KEEP_GOING=1  go on to the next package after a failure
             HANG_MIN=<min>, STEP_TIMEOUT=<min>  watch for a stuck step
EOF
		;;
esac
exit 0
