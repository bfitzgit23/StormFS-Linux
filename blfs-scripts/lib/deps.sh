#!/bin/sh
# deps.sh - host dependency handling that works on any distribution.
#
# The builder needs a small set of host tools. This file finds the host's
# package manager, maps the tool list to that manager's package names, and
# installs what is missing (or prints the exact command when it may not
# install anything).
#
# Supported managers: apt, dnf, yum, pacman, zypper, apk, xbps, emerge,
# slapt-get, eopkg, swupd, nix-env, brew.  Unknown managers still work for
# building, they just cannot auto-install: run "blfs.sh host" and copy the
# printed command.

HOST_DEPS="gcc make pkgconf m4 flex bison gawk texinfo gettext patch tar xz zstd \
curl wget rsync cpio bc perl python3 dialog xorriso squashfs-tools mtools \
dosfstools grub mountpoint"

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

# missing_tools [list] - prints the tools that are not on PATH
missing_tools() {
	list=${1:-$HOST_DEPS}
	for t in $list; do
		case $t in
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
		gcc)        case $m in apk) echo gcc ;; *) echo gcc ;; esac ;;
		pkgconf)    case $m in
						apt) echo pkg-config ;;
						apk) echo pkgconf ;;
						*) echo pkgconf ;;
					esac ;;
		python3)    case $m in
						apt) echo python3 ;;
						*) echo python3 ;;
					esac ;;
		squashfs-tools) echo squashfs-tools ;;
		grub)       case $m in
						apt) echo grub-pc-bin ;;
						dnf|yum) echo grub2-tools ;;
						pacman) echo grub ;;
						zypper) echo grub2 ;;
						apk) echo grub ;;
						*) echo grub ;;
					esac ;;
		mkfs.vfat)  case $m in
						apt) echo dosfstools ;;
						dnf|yum) echo dosfstools ;;
						*) echo dosfstools ;;
					esac ;;
		mountpoint) echo util-linux ;;
		xorriso)    echo xorriso ;;
		mtools)     echo mtools ;;
		zstd)       echo zstd ;;
		bc)         echo bc ;;
		*)          echo "$t" ;;
	esac
}

# install_cmd <manager> <packages...> - the command line to install them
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
		nix)    echo "# nix: add the tools to your profile, e.g. nix-env -iA nixpkgs.gcc nixpkgs.xorriso" ;;
		brew)   echo "brew install $*" ;;
		*)      echo "# unknown package manager: install these yourself: $*" ;;
	esac
}

# deps_check [--install] [--iso] - report (and optionally install) host tools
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
}
