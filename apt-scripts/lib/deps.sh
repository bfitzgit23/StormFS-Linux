#!/bin/sh
# deps.sh - host tools for the dpkg/apt tree.
#
# The builder needs the same tools as the pacman tree plus the Debian
# packaging tools.  This file finds the host package manager, maps the tools
# to that manager's package names and prints (or runs) the install command.

HOST_DEPS="gcc g++ make pkgconf m4 flex bison gawk texinfo gettext patch tar \
xz zstd curl wget rsync cpio bc perl python3 dialog dpkg dpkg-dev fakeroot \
xorriso squashfs-tools mtools dosfstools grub mountpoint"

# Tools that must exist for the ISO stage.
ISO_DEPS="xorriso mksquashfs grub-mkimage grub-mkrescue mtools mkfs.vfat dialog"

host_manager() {
	for m in apt-get dnf yum pacman zypper apk xbps-install emerge slapt-get eopkg swupd nix-env brew; do
		if have "$m"; then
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

# missing_tools [list] - tools that are not on PATH, as package hints
missing_tools() {
	list=${1:-$HOST_DEPS}
	for t in $list; do
		case $t in
			dpkg-dev)   have dpkg-scanpackages || echo dpkg-dev ;;
			dpkg)       have dpkg-deb || echo dpkg ;;
			mountpoint) have mountpoint || echo mountpoint ;;
			mksquashfs) have mksquashfs || echo squashfs-tools ;;
			grub-mkimage) have grub-mkimage || echo grub ;;
			*) have "$t" || echo "$t" ;;
		esac
	done | sort -u
}

# map_tool <tool> <manager> - the package name that provides the tool
map_tool() {
	t=$1; m=$2
	case $t in
		pkgconf)  case $m in apt) echo pkg-config ;; *) echo pkgconf ;; esac ;;
		grub)     case $m in
					apt) echo grub-pc-bin ;;
					dnf|yum) echo grub2-tools ;;
					zypper) echo grub2 ;;
					*) echo grub ;;
				esac ;;
		mkfs.vfat) echo dosfstools ;;
		mountpoint) echo util-linux ;;
		dpkg-dev) echo dpkg-dev ;;
		dpkg)     echo dpkg ;;
		*)        echo "$t" ;;
	esac
}

install_cmd() {
	m=$1; shift
	case $m in
		apt)    echo "apt-get install -y $*" ;;
		dnf)    echo "dnf install -y $*" ;;
		yum)    echo "yum install -y $*" ;;
		pacman) echo "pacman -S --needed --noconfirm $*" ;;
		zypper) echo "zypper install -y $*" ;;
		apk)    echo "apk add $*" ;;
		xbps)   echo "xbps-install -Sy $*" ;;
		emerge) echo "emerge --ask=n $*" ;;
		slapt-get) echo "slapt-get -y --install $*" ;;
		eopkg)  echo "eopkg install -y $*" ;;
		swupd)  echo "swupd bundle-add $*" ;;
		nix)    echo "# nix: nix-env -iA nixpkgs.gcc nixpkgs.dpkg nixpkgs.xorriso" ;;
		brew)   echo "brew install $*" ;;
		*)      echo "# unknown package manager: install these yourself: $*" ;;
	esac
}

deps_check() {
	do_install=0
	list=$HOST_DEPS
	for a in "$@"; do
		case $a in
			--install|-i) do_install=1 ;;
			--iso) list="$HOST_DEPS $ISO_DEPS" ;;
		esac
	done

	mgr=$(host_manager)
	miss=$(missing_tools "$list")
	[ -z "$miss" ] && { ok "host tools present"; return 0; }

	warn "missing host tools: $(echo "$miss" | tr '\n' ' ')"
	pkgs=""
	for t in $miss; do
		p=$(map_tool "$t" "$mgr")
		case " $pkgs " in *" $p "*) ;; *) pkgs="$pkgs $p" ;; esac
	done

	cmd=$(install_cmd "$mgr" $pkgs)
	msg "host package manager: $mgr"
	msg "install command: $cmd"

	[ "$do_install" = 1 ] || { msg "re-run with --install to run it"; return 1; }
	[ "$mgr" = unknown ] && { err "cannot auto-install on this host"; return 1; }

	if is_root; then
		sh -c "$cmd"
	else
		have sudo || die "not root and sudo is missing; run as root: $cmd"
		sudo sh -c "$cmd"
	fi

	miss=$(missing_tools "$list")
	[ -z "$miss" ] && { ok "host tools installed"; return 0; }
	err "still missing: $(echo "$miss" | tr '\n' ' ')"
	return 1
}

deps_report() {
	printf 'host      : %s\n' "$(uname -srm 2>/dev/null)"
	printf 'manager   : %s\n' "$(host_manager)"
	printf 'missing   : %s\n' "$(missing_tools "$HOST_DEPS $ISO_DEPS" | tr '\n' ' ')"
	printf 'root      : %s\n' "$(is_root && echo yes || echo no)"
	printf 'dpkg      : %s\n' "$(have dpkg-deb && dpkg-deb --version | head -n1 || echo none)"
}
