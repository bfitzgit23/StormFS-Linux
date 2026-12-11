#!/bin/sh
#
# blfs.sh - BLFS packages for a Linux From Scratch system that uses pacman and
# SysVinit, plus the install ISO.
#
# The base system comes from ../lfs-scripts (LFS book, pacman edition, SysVinit
# bootscripts).  This driver adds, in order:
#
#   kernel    linux-firmware and dracut (the initramfs generator)
#   drivers   NVIDIA GPU driver
#   x11       Xorg, the input stack and the GTK3 libraries
#   multilib  the 32-bit runtime and its X libraries (only when MULTILIB=1)
#   desktop   XFCE 4.20 with the full goodies set, and LightDM
#   extras    Firefox, Chromium, LibreOffice, Wine, VirtualBox, and friends
#   qt6       Qt6 base libraries (manifest/qt6.conf)
#   slfs      the Supplemental LFS package set (manifest/slfs.conf)
#   installer Calamares with the StormFS preset
#   iso       a hybrid BIOS+UEFI ISO of the finished system
#
# Every package build records a line in state/build.state.  Re-running a
# command skips what is already ok; a failed or interrupted step runs again.
# Set FORCE=1 to rebuild everything.
#
#   ./blfs.sh                 interactive menu (dialog, whiptail or plain text)
#   ./blfs.sh status          what is done, running or failed
#   ./blfs.sh host            check host tools, --install to install them
#   ./blfs.sh base [stage]    run the LFS base stages
#   ./blfs.sh ports           write PKGBUILDs from the manifests
#   ./blfs.sh deps [group]    resolved build order, and any dependency that a
#                             later group builds
#   ./blfs.sh kernel          install linux-firmware and dracut
#   ./blfs.sh initramfs       build /boot/initramfs-<kver>.img with dracut
#   ./blfs.sh multilib        build the 32-bit runtime
#   ./blfs.sh drivers         build NVIDIA
#   ./blfs.sh x11             build Xorg and the GTK3 stack
#   ./blfs.sh desktop         build XFCE and LightDM
#   ./blfs.sh extras          build the application set
#   ./blfs.sh qt6             build the Qt6 base libraries
#   ./blfs.sh slfs            build the Supplemental LFS set
#   ./blfs.sh installer       build Calamares and install the preset
#   ./blfs.sh iso [file.iso]  build the ISO
#   ./blfs.sh all [file.iso]  everything, in order
#
# Environment: LFS (target rootfs, default /mnt/lfs), MULTILIB (0|1),
#              FORCE (0|1), KERNEL (kernel version for the base build).

HERE=$(cd "$(dirname "$0")" && pwd)
# common.sh takes the build root from here; it must not guess from $0.
BLFS_SCRIPTS_DIR=$HERE
export BLFS_SCRIPTS_DIR
. "$HERE/lib/common.sh"
. "$HERE/lib/tui.sh"
. "$HERE/lib/deps.sh"
. "$HERE/lib/ports.sh"

LFS_SCRIPTS=$(cd "$HERE/../lfs-scripts" 2>/dev/null && pwd)
MULTILIB=${MULTILIB:-0}
GROUPS="kernel drivers x11 multilib desktop extras qt6 slfs installer"
PREREQ_MODULES="glib-2.0 gtk+-3.0 x11 xrandr dbus-1 libnotify"

usage() {
	cat <<EOF
blfs.sh $BLFS_VERSION - BLFS packages for LFS + pacman + SysVinit

usage: $0 [command] [args]

  (no command)     interactive menu
  status           state of every recorded step
  host [--install] check (and install) host build tools on any distribution
  layout           create the target FHS layout at $LFS (needs sudo)
  net              check the network, turn off Wi-Fi power saving
  check            verify the desktop prerequisites inside the target
  base [stage]     run the LFS base build: sources 1 2 3 kernel (default: 2)
  ports            regenerate PKGBUILDs from manifest/*.conf
  deps [group]     show the dependency-resolved order; with no group, check
                   that nothing needs a package a later group builds
  kernel           install linux-firmware and dracut
  initramfs        build the initramfs for every installed kernel
  multilib         build the 32-bit runtime and its X libraries
                   (needs MULTILIB=1, runs after x11)
  drivers          build NVIDIA
  x11              build Xorg, the input stack and GTK3
  desktop          build XFCE 4.20 + goodies + LightDM
  extras           build the application set
  qt6              build the Qt6 base libraries
  slfs             build the Supplemental LFS set (the whole SLFS book)
  installer        build Calamares and install the StormFS preset
  iso [file.iso]   build the hybrid BIOS/UEFI ISO
  all [file.iso]   host + ports + base + every group + initramfs + iso
  clean            remove work/, state/ and logs/ (asks first)

environment: LFS=$LFS  MULTILIB=$MULTILIB  FORCE=${FORCE:-0}
ISO output:  $ISO_DIR
EOF
}

# ------------------------------------------------------------- target --------
ensure_mkpkg() {
	[ -x "$LFS/usr/bin/mkpkg" ] && return 0
	if [ -f "$LFS_SCRIPTS/files/mkpkg" ]; then
		install -m755 "$LFS_SCRIPTS/files/mkpkg" "$LFS/usr/bin/mkpkg"
		ok "installed mkpkg into the target"
		return 0
	fi
	die "mkpkg missing in the target and in $LFS_SCRIPTS/files/"
}

# build_pkg <name> <dir-with-PKGBUILD>
build_pkg() {
	name=$1; dir=$2
	[ -f "$dir/PKGBUILD" ] || { err "no PKGBUILD for $name"; return 1; }
	ensure_mkpkg
	mkdir -p "$LFS/sources/blfs-ports/$name" "$LOGS/pkg"
	rm -rf "$LFS/sources/blfs-ports/$name"
	cp -a "$dir" "$LFS/sources/blfs-ports/$name"
	logf="$LOGS/pkg/$name.log"
	printf '# build %s at %s\n' "$name" "$(date -u +%FT%TZ)" > "$logf"
	msg "build $name"
	if in_target "mkpkg /sources/blfs-ports/$name" >> "$logf" 2>&1; then
		return 0
	fi
	tail -n 30 "$logf" >&2
	return 1
}

build_group() {
	g=$1
	list=$(group_members "$g") || return 1
	[ -n "$list" ] || { skip "group $g is empty"; return 0; }
	[ "$g" = multilib ] && [ "$MULTILIB" != 1 ] && {
		skip "group multilib (MULTILIB=0)"
		return 0
	}
	need_target "building group $g"
	_mounts
	fail=0
	echo "$list" | while read -r name dir; do
		[ -n "$name" ] || continue
		run_step "pkg:$name" build_pkg "$name" "$dir" || exit 1
	done || fail=1
	_umounts
	[ "$fail" = 0 ] || { err "group $g stopped; fix the log and re-run"; return 1; }
	ok "group $g complete"
}

# ---------------------------------------------------------------- stages -----
# The FHS tree in the target.  Every later step writes into $LFS through a
# chroot, so this is the first command after the partition is mounted.  It
# needs root: it sets /root to 0750 and /tmp to 1777.
cmd_layout() {
	[ -n "$LFS_SCRIPTS" ] || die "lfs-scripts/ not found next to blfs-scripts/"
	create_layout
	ok "layout ready: $LFS"
}

# The network that every download uses.  The Broadcom DW1560 (14e4:43b1) runs
# only with wl, and wl stalls with power saving on, so this turns it off and
# waits for the link.
cmd_net() {
	net_prepare
	net_summary
}

cmd_ports() {
	gen_manifest "$MANIFEST/x11.conf"
	gen_manifest "$MANIFEST/xfce.conf"
	gen_manifest "$MANIFEST/slfs.conf"
	gen_manifest "$MANIFEST/lib32.conf"
	# A dependency that a later group builds would fail at install time, so
	# warn now rather than in the middle of a long build.
	resolve_groups || warn "fix the order above before building"
}

# deps [group] - resolved build order.  Without a group, check the groups.
cmd_deps() {
	g=${1:-}
	if [ -n "$g" ]; then
		group_members "$g" | awk '{print $1}'
		return 0
	fi
	resolve_groups
}

cmd_check() {
	need_target "the desktop prerequisite check"
	_mounts
	miss=""
	for m in $PREREQ_MODULES; do
		if ! in_target "pkg-config --exists '$m'" 2>/dev/null; then
			miss="$miss $m"
		fi
	done
	_umounts
	if [ -z "$miss" ]; then
		ok "desktop prerequisites present"
		return 0
	fi
	warn "missing pkg-config modules:$miss"
	warn "build the X11 and desktop stack first: './blfs.sh x11', then './blfs.sh desktop'"
	return 1
}

# The initramfs the bootloader loads.  dracut writes one image per installed
# kernel; the helper lives in the dracut package (/usr/lib/stormfs/initramfs.sh).
cmd_initramfs() {
	need_target "building the initramfs"
	if [ ! -x "$LFS/usr/lib/stormfs/initramfs.sh" ]; then
		err "no initramfs generator in $LFS; run './blfs.sh kernel' first"
		return 1
	fi
	_mounts
	step_begin "initramfs"
	if in_target /usr/lib/stormfs/initramfs.sh; then
		step_done "initramfs"
		_umounts
		ok "initramfs built in $LFS/boot"
		return 0
	fi
	step_fail "initramfs"
	_umounts
	err "the initramfs step failed; the dracut output above says why"
	return 1
}

cmd_base() {
	stage=${1:-2}
	[ -n "$LFS_SCRIPTS" ] || die "lfs-scripts/ not found next to blfs-scripts/"
	LFS="$LFS" KERNEL="${KERNEL:-7.4-rc6}" sh "$LFS_SCRIPTS/bootstrap.sh" "$stage"
}

cmd_iso() {
	out=${1:-$ISO_DIR/stormfs-$(date +%Y%m%d).iso}
	[ -f "$HERE/iso/mkiso.sh" ] || die "iso/mkiso.sh missing"
	sh "$HERE/iso/mkiso.sh" --rootfs "$LFS" --output "$out"
}

cmd_installer() {
	build_group installer || return 1
	step_begin "installer:preset"
	if sh "$HERE/calamares/install-preset.sh" "$LFS"; then
		step_done "installer:preset"
		ok "Calamares preset installed in $LFS/etc/calamares"
	else
		step_fail "installer:preset"
		return 1
	fi
}

cmd_all() {
	iso_out=$1
	run_step host deps_check --install || warn "host dependency install failed; continuing"
	run_step layout create_layout || die "the target layout failed"
	run_step ports cmd_ports
	if [ ! -d "$LFS/usr/bin" ]; then
		run_step base install_base
	fi
	for g in $GROUPS; do
		build_group "$g" || die "group $g failed; re-run './blfs.sh $g' after the fix"
	done
	# The initramfs belongs to the finished system, so it comes after the
	# groups (dracut is in the kernel group) and before the ISO is packed.
	cmd_initramfs || die "initramfs failed; re-run './blfs.sh initramfs' after the fix"
	cmd_iso "$iso_out"
}

install_base() {
	cmd_base sources
	cmd_base 1
	is_root || die "the base build needs root"
	cmd_base 2
	cmd_base kernel
}

# ------------------------------------------------------------------ menu -----
menu() {
	while :; do
		choice=$(tui_menu "StormFS build menu - target: $LFS" \
			status   "show finished / failed steps" \
			host     "check host tools" \
			layout   "create the target layout (root)" \
			net      "check the network (Wi-Fi power saving off)" \
			ports    "write PKGBUILDs from manifests" \
			deps     "show the resolved build order" \
			base     "run the LFS base build" \
			kernel   "linux-firmware + dracut" \
			initramfs "build the initramfs" \
			multilib "build the 32-bit runtime" \
			drivers  "build NVIDIA" \
			x11      "build Xorg and GTK3" \
			desktop  "build XFCE + LightDM" \
			extras   "build the applications" \
			qt6      "build Qt6 base" \
			slfs     "build the Supplemental LFS set" \
			installer "build Calamares + preset" \
			iso      "build the ISO" \
			all      "do everything" \
			quit     "leave" ) || return 0
		case $choice in
			status)    state_summary ;;
			host)      deps_report; deps_check ;;
			layout)    cmd_layout ;;
			net)       cmd_net ;;
			ports)     cmd_ports ;;
			deps)      cmd_deps "$(tui_input 'group (empty for the check)' '')" ;;
			base)      cmd_base "$(tui_input 'LFS stage' 2)" ;;
			kernel)    build_group kernel ;;
			initramfs) cmd_initramfs ;;
			multilib)  MULTILIB=1 build_group multilib ;;
			drivers)   build_group drivers ;;
			x11)       cmd_check; build_group x11 ;;
			desktop)   cmd_check; build_group desktop ;;
			extras)    build_group extras ;;
			qt6)       build_group qt6 ;;
			slfs)      build_group slfs ;;
			installer) cmd_installer ;;
			iso)       cmd_iso "$(tui_input 'ISO path' "$ISO_DIR/stormfs-$(date +%Y%m%d).iso")" ;;
			all)       cmd_all ;;
			quit)      return 0 ;;
			*)         ;;
		esac
		printf '\n'; printf 'press enter to return to the menu: '; read -r _ || true
	done
}

# ------------------------------------------------------------------- main ----
_state_init

case ${1:-} in
	'')        menu ;;
	status)    state_summary ;;
	host)      shift; deps_report; deps_check "$@" ;;
	layout)    cmd_layout ;;
	net)       cmd_net ;;
	check)     cmd_check ;;
	base)      shift; cmd_base "$@" ;;
	ports)     cmd_ports ;;
	deps)      shift; cmd_deps "$@" ;;
	kernel)    build_group kernel ;;
	initramfs) cmd_initramfs ;;
	multilib)  MULTILIB=1 build_group multilib ;;
	drivers)   build_group drivers ;;
	x11)       build_group x11 ;;
	desktop)   build_group desktop ;;
	extras)    build_group extras ;;
	qt6)       build_group qt6 ;;
	slfs)      build_group slfs ;;
	installer) cmd_installer ;;
	iso)       shift; cmd_iso "$@" ;;
	all)       shift; cmd_all "$@" ;;
	clean)
		if tui_yesno "remove work/, state/ and logs/ under $BLFS_ROOT?"; then
			rm -rf "$WORK" "$STATE" "$LOGS"
			ok "cleaned"
		fi
		;;
	help|-h|--help) usage ;;
	*) usage; exit 1 ;;
esac
exit 0
