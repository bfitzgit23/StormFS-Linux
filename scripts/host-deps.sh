#!/bin/sh
# host-deps.sh - host tools for every tree in this repository.
#
# One place that answers three questions, for lfs-scripts, blfs-scripts and
# apt-scripts alike:
#
#   1. which package manager is on this host?
#   2. which of the build tools are missing?
#   3. what is the exact install command for this manager?
#
# The trees differ in what they need (the base needs fewer tools than BLFS, the
# apt tree needs the Debian tools), so each tree sets HOST_DEPS (and ISO_DEPS)
# before it sources this file.  Nothing here installs anything by itself:
# deps_check runs the command only when it is called with --install and the
# user is root (or sudo is present).
#
# Package names below were checked for apt (Debian, Ubuntu), dnf (Fedora),
# pacman (Arch), emerge (Gentoo), zypper (openSUSE) and apk (Alpine).  A tool
# with no entry for a manager falls back to its own name, which is right on
# most distributions and wrong on a few: the printed command is then a hint,
# not a promise.  Gentoo, for example, has no dpkg-dev package at all, and
# dpkg is app-arch/dpkg.

HD_ISO_DEPS=${ISO_DEPS:-}

# Tools that are only needed to pack an ISO.
host_iso_deps() { printf '%s\n' "$HD_ISO_DEPS"; }

host_manager() {
	for m in apt-get dnf yum pacman zypper apk xbps-install emerge slapt-get eopkg swupd nix-env brew; do
		if command -v "$m" >/dev/null 2>&1; then
			case $m in
				apt-get) echo apt ;;
				xbps-install) echo xbps ;;
				nix-env) echo nix ;;
				*) echo "$m" ;;
			esac
			return 0
		fi
	done
	echo unknown
}

# _have <command>
_have() { command -v "$1" >/dev/null 2>&1; }

# _tool_cmd <tool> - the command that proves the tool is there
_tool_cmd() {
	case $1 in
		dpkg-dev) echo dpkg-scanpackages ;;
		dpkg)     echo dpkg-deb ;;
		grub)     echo grub-mkimage ;;
		squashfs-tools) echo mksquashfs ;;
		dosfstools) echo mkfs.vfat ;;
		mtools)   echo mcopy ;;
		texinfo)  echo makeinfo ;;
		e2fsprogs) echo mkfs.ext4 ;;
		util-linux) echo lsblk ;;
		gdisk)    echo sgdisk ;;
		*) echo "$1" ;;
	esac
}

# missing_tools [list] - the tools from the list that are not on PATH
missing_tools() {
	list=${1:-$HOST_DEPS}
	for t in $list; do
		_have "$(_tool_cmd "$t")" || echo "$t"
	done | sort -u
}

# map_tool <tool> <manager> - the package that provides the tool
#
# Only the entries that really differ are listed; the fallback is the tool's
# own name.
map_tool() {
	t=$1; m=$2

	# The ISO list names the commands (mksquashfs, grub-mkimage, mkfs.vfat,
	# mcopy) and the build lists name the tool (texinfo).  Both must reach the
	# same package, so reduce the name to one form first.
	case $t in
		mksquashfs|squashfs-tools) t=squashfs-tools ;;
		grub-mkimage|grub-mkrescue|grub-install) t=grub ;;
		mkfs.vfat|mkfs.fat) t=dosfstools ;;
		mkfs.ext4|mkfs.ext3|mkfs.ext2|mke2fs|e2fsck) t=e2fsprogs ;;
		wipefs|lsblk|blkid|findmnt|mountpoint) t=util-linux ;;
		sgdisk|gdisk|sgdisk-parts) t=gdisk ;;
		mcopy|mmd|mformat|mdel|mattrib) t=mtools ;;
		makeinfo|install-info|texi2any) t=texinfo ;;
	esac

	case $m in
		apt)
			case $t in
				pkgconf)   echo pkg-config ;;
				xz)        echo xz-utils ;;
				grub)      echo grub-pc-bin ;;
				mountpoint) echo util-linux ;;
				*)         echo "$t" ;;
			esac ;;
		dnf|yum)
			case $t in
				g++)       echo gcc-c++ ;;
				pkgconf)   echo pkgconf ;;
				xz)        echo xz ;;
				gettext)   echo gettext ;;
				texinfo)   echo texinfo ;;
				grub)      echo grub2-tools ;;
				dpkg)      echo dpkg ;;
				dpkg-dev)  echo dpkg-devel ;;
				*)         echo "$t" ;;
			esac ;;
		pacman)
			case $t in
				python3)   echo python ;;
				gdisk)     echo gptfdisk ;;
				*)         echo "$t" ;;
			esac ;;
		zypper)
			case $t in
				g++)       echo gcc-c++ ;;
				pkgconf)   echo pkg-config ;;
				gettext)   echo gettext-tools ;;
				squashfs-tools) echo squashfs ;;
				grub)      echo grub2 ;;
				*)         echo "$t" ;;
			esac ;;
		apk)
			case $t in
				g++)       echo g++ ;;
				mountpoint) echo util-linux-misc ;;
				*)         echo "$t" ;;
			esac ;;
		xbps)
			case $t in
				squashfs-tools) echo squashfs-tools ;;
				*)         echo "$t" ;;
			esac ;;
		emerge)
			# Gentoo atoms.  There is no dpkg-dev package here: dpkg is
			# app-arch/dpkg, and its tools ship in that one package.
			case $t in
				gcc|g++)   echo sys-devel/gcc ;;
				make)      echo sys-devel/make ;;
				m4)        echo sys-devel/m4 ;;
				flex)      echo sys-devel/flex ;;
				bison)     echo sys-devel/bison ;;
				patch)     echo sys-devel/patch ;;
				bc)        echo sys-devel/bc ;;
				gettext)   echo sys-devel/gettext ;;
				gawk)      echo sys-apps/gawk ;;
				texinfo)   echo sys-apps/texinfo ;;
				tar)       echo app-arch/tar ;;
				xz)        echo app-arch/xz-utils ;;
				zstd)      echo app-arch/zstd ;;
				cpio)      echo app-arch/cpio ;;
				unzip)     echo app-arch/unzip ;;
				dpkg)      echo app-arch/dpkg ;;
				dpkg-dev)  echo app-arch/dpkg ;;
				pkgconf)   echo dev-util/pkgconf ;;
				dialog)    echo dev-util/dialog ;;
				perl)      echo dev-lang/perl ;;
				python3)   echo dev-lang/python ;;
				curl)      echo net-misc/curl ;;
				wget)      echo net-misc/wget ;;
				rsync)     echo net-misc/rsync ;;
				xorriso)   echo dev-libs/libisoburn ;;
				squashfs-tools) echo sys-fs/squashfs-tools ;;
				mtools)    echo sys-fs/mtools ;;
				dosfstools) echo sys-fs/dosfstools ;;
				e2fsprogs) echo sys-fs/e2fsprogs ;;
				util-linux) echo sys-apps/util-linux ;;
				gdisk)     echo sys-apps/gdisk ;;
				parted)    echo sys-block/parted ;;
				grub)      echo sys-boot/grub ;;
				fakeroot)  echo sys-apps/fakeroot ;;
				*)         echo "$t" ;;
			esac ;;
		slapt-get|eopkg|brew)
			case $t in
				pkgconf) echo pkg-config ;;
				*)       echo "$t" ;;
			esac ;;
		nix)
			case $t in
				g++|gcc) echo nixpkgs.gcc ;;
				*)       echo "nixpkgs.$t" ;;
			esac ;;
		*)
			echo "$t" ;;
	esac
}

# install_cmd <manager> <package>... - the command that installs them
install_cmd() {
	m=$1; shift
	[ $# -gt 0 ] || return 1
	case $m in
		apt)       echo "apt-get install -y $*" ;;
		dnf)       echo "dnf install -y $*" ;;
		yum)       echo "yum install -y $*" ;;
		pacman)    echo "pacman -S --needed --noconfirm $*" ;;
		zypper)    echo "zypper install -y $*" ;;
		apk)       echo "apk add $*" ;;
		xbps)      echo "xbps-install -Sy $*" ;;
		emerge)    echo "emerge --ask=n $*" ;;
		slapt-get) echo "slapt-get -y --install $*" ;;
		eopkg)     echo "eopkg install -y $*" ;;
		swupd)     echo "swupd bundle-add $*" ;;
		nix)       echo "nix-env -i $*" ;;
		brew)      echo "brew install $*" ;;
		*)         echo "# unknown package manager: install these yourself: $*" ;;
	esac
}

# _root_or_sudo - true when this process can install packages
_root_or_sudo() {
	[ "$(id -u)" = 0 ] && return 0
	_have sudo
}

# _run_install <command>
_run_install() {
	if [ "$(id -u)" = 0 ]; then
		sh -c "$1"
	else
		sudo sh -c "$1"
	fi
}

# deps_check [--install] [--iso]
#
# The caller sets HOST_DEPS and ISO_DEPS before sourcing this file.  Returns 0
# when every tool is present after the check (and the install, if asked).
deps_check() {
	hd_do_install=0
	hd_list=${HOST_DEPS:-}
	for a in "$@"; do
		case $a in
			--install|-i) hd_do_install=1 ;;
			--iso) hd_list="$hd_list $HD_ISO_DEPS" ;;
		esac
	done

	hd_mgr=$(host_manager)
	hd_miss=$(missing_tools "$hd_list")
	if [ -z "$hd_miss" ]; then
		printf 'ok  host tools present\n'
		return 0
	fi

	printf 'warn missing host tools: %s\n' "$(printf '%s' "$hd_miss" | tr '\n' ' ')" >&2

	hd_pkgs=""
	for t in $hd_miss; do
		p=$(map_tool "$t" "$hd_mgr")
		case " $hd_pkgs " in *" $p "*) ;; *) hd_pkgs="$hd_pkgs $p" ;; esac
	done
	hd_pkgs=${hd_pkgs# }

	hd_cmd=$(install_cmd "$hd_mgr" "$hd_pkgs")
	printf 'host package manager: %s\n' "$hd_mgr"
	printf 'install command: %s\n' "$hd_cmd"

	case " $hd_miss " in
		*" dpkg "*|*" dpkg-dev "*)
			if [ "$hd_mgr" = emerge ]; then
				printf 'note: Gentoo has no dpkg-dev package; dpkg is app-arch/dpkg and carries its own tools\n'
			fi ;;
	esac

	[ "$hd_do_install" = 1 ] || { printf 're-run with --install to run it\n'; return 1; }
	[ "$hd_mgr" = unknown ] && { printf 'error: cannot auto-install on this host\n' >&2; return 1; }
	_root_or_sudo || { printf 'error: not root and sudo is missing; run as root: %s\n' "$hd_cmd" >&2; return 1; }

	_run_install "$hd_cmd" || { printf 'error: the install command failed\n' >&2; return 1; }

	hd_miss=$(missing_tools "$hd_list")
	[ -z "$hd_miss" ] && { printf 'ok  host tools installed\n'; return 0; }
	printf 'error: still missing: %s\n' "$(printf '%s' "$hd_miss" | tr '\n' ' ')" >&2
	return 1
}

# deps_report - one screen of host facts, for "status" and "host"
deps_report() {
	printf 'host      : %s\n' "$(uname -srm 2>/dev/null)"
	printf 'manager   : %s\n' "$(host_manager)"
	printf 'missing   : %s\n' "$(missing_tools "${HOST_DEPS:-} ${HD_ISO_DEPS:-}" | tr '\n' ' ')"
	printf 'root      : %s\n' "$([ "$(id -u)" = 0 ] && echo yes || echo no)"
}
