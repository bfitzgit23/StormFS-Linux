#!/bin/sh
#
# apt.sh - BLFS packages for a Linux From Scratch system that uses dpkg and
#          apt, plus SysVinit.
#
# This is the second packaging layer of the tree.  ../blfs-scripts builds the
# same packages as PKGBUILDs and installs them with pacman; this driver builds
# them as .deb files with dpkg-deb and installs them with apt-get.  The tarball
# tables in ../blfs-scripts/manifest are shared, so versions and hashes never
# differ between the two trees.  Only the packaging changes.
#
# Groups, in order:
#
#   pm        dpkg and apt: the package manager itself
#   x11       Xorg, the input stack, B7/GTK3 and dbus
#   multilib  the 32-bit runtime and its X libraries (only when MULTILIB=1)
#   desktop   XFCE 4.20 and its goodies
#   slfs      the Supplemental LFS package set
#
# The base system and its kernel come from ../lfs-scripts, as the LFS book
# describes, so this tree starts at the first BLFS package.
#
#   ./apt.sh                 interactive menu
#   ./apt.sh status          what is done, running or failed
#   ./apt.sh host            check host tools, --install to install them
#   ./apt.sh base [stage]    run the LFS base stages
#   ./apt.sh ports           write build.sh files from the manifests
#   ./apt.sh deps [group]    resolved build order, and the cross-group check
#   ./apt.sh repo            rebuild the local repository index and sources.list
#   ./apt.sh pm              build dpkg and apt
#   ./apt.sh x11             build Xorg, the input stack, GTK3 and dbus
#   ./apt.sh multilib        build the 32-bit runtime
#   ./apt.sh desktop         build XFCE
#   ./apt.sh slfs            build the Supplemental LFS set
#   ./apt.sh iso [file.iso]  build the ISO with the shared ISO script
#   ./apt.sh all [file.iso]  everything, in order
#
# Environment: LFS (target rootfs, /mnt/lfs), MULTILIB (0|1), FORCE (0|1).

HERE=$(cd "$(dirname "$0")" && pwd)
APT_SCRIPTS_DIR=$HERE
export APT_SCRIPTS_DIR
. "$HERE/lib/common.sh"
. "$HERE/lib/tui.sh"
. "$HERE/lib/deps.sh"
. "$HERE/lib/ports.sh"

LFS_SCRIPTS=$(cd "$HERE/../lfs-scripts" 2>/dev/null && pwd)
MULTILIB=${MULTILIB:-0}
GROUPS="pm x11 multilib desktop slfs"
PREREQ_MODULES="dbus-1 glib-2.0 gtk+-3.0 x11 xrandr libnotify"

usage() {
	cat <<EOF
apt.sh $APT_VERSION - BLFS packages for LFS + dpkg + apt + SysVinit

usage: $0 [command] [args]

  (no command)     interactive menu
  status           state of every recorded step
  host [--install] check (and install) host build tools
  check            verify the desktop prerequisites inside the target
  base [stage]     run the LFS base build (default stage: 2)
  ports            regenerate the deb ports from manifest/*.conf
  deps [group]     show the dependency-resolved order; with no group, check
                   that nothing needs a package a later group builds
  repo             rebuild Packages and the apt sources.list entry
  pm               build dpkg and apt
  x11              build Xorg, the input stack and GTK3
  multilib         build the 32-bit runtime and its X libraries
                   (needs MULTILIB=1, runs after x11)
  desktop          build XFCE 4.20 and the goodies
  slfs             build the Supplemental LFS set
  iso [file.iso]   build the hybrid BIOS/UEFI ISO
  all [file.iso]   host + ports + base + every group + ISO
  clean            remove work/, state/ and logs/ (asks first)

environment: LFS=$LFS  MULTILIB=$MULTILIB  FORCE=${FORCE:-0}
repository:  $LFS$APT_REPO  (file: URL inside the target)
tables:      $MANIFEST, then $SHARED_MANIFEST
ISO output:  $ISO_DIR
EOF
}

# ------------------------------------------------------------- target --------
# deb.sh has to be inside the target: every generated build.sh sources it.
ensure_helper() {
	mkdir -p "$LFS/sources/apt-build"
	install -m644 "$HERE/lib/deb.sh" "$LFS/sources/apt-build/deb.sh" ||
		die "cannot install deb.sh into $LFS/sources/apt-build"
	ok "installed the build helper in the target"
}

# build_pkg <name> <dir>
build_pkg() {
	name=$1; dir=$2
	[ -f "$dir/build.sh" ] || { err "no build.sh for $name"; return 1; }
	ensure_helper
	mkdir -p "$LFS/sources/apt-ports" "$LOGS/pkg"
	rm -rf "$LFS/sources/apt-ports/$name"
	cp -a "$dir" "$LFS/sources/apt-ports/$name"
	logf="$LOGS/pkg/$name.log"
	printf '# build %s at %s\n' "$name" "$(date -u +%FT%TZ)" > "$logf"
	msg "build $name"
	if in_target "cd /sources/apt-ports/$name && sh -e ./build.sh" >> "$logf" 2>&1; then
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
# The local repository must exist and apt must know it before the first install.
cmd_repo() {
	need_target "preparing the local repository"
	_mounts
	if in_target "mkdir -p '$APT_REPO' /etc/apt/sources.list.d
		printf 'deb [trusted=yes] file://$APT_REPO ./\n' > /etc/apt/sources.list.d/stormfs.list
		cd '$APT_REPO' && dpkg-scanpackages . /dev/null > Packages 2>/dev/null; gzip -9c Packages > Packages.gz"; then
		_umounts
		ok "repository ready: file://$APT_REPO"
		return 0
	fi
	_umounts
	err "building the repository index failed: is dpkg installed in the target?"
	return 1
}

cmd_ports() {
	gen_manifest "$(_manifest_path x11.conf)"
	gen_manifest "$(_manifest_path xfce.conf)"
	gen_manifest "$(_manifest_path slfs.conf)"
	gen_manifest "$(_manifest_path lib32.conf)"
	resolve_groups || warn "fix the order above before building"
}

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
	warn "build the X11 and desktop groups first: './apt.sh x11', then './apt.sh desktop'"
	return 1
}

cmd_base() {
	stage=${1:-2}
	[ -n "$LFS_SCRIPTS" ] || die "lfs-scripts/ not found next to apt-scripts/"
	LFS="$LFS" KERNEL="${KERNEL:-7.3.8}" sh "$LFS_SCRIPTS/bootstrap.sh" "$stage"
}

cmd_iso() {
	out=${1:-$ISO_DIR/stormfs-apt-$(date +%Y%m%d).iso}
	[ -f "$ISO_SCRIPTS/mkiso.sh" ] || die "iso/mkiso.sh missing in blfs-scripts"
	mkdir -p "$(dirname "$out")"
	sh "$ISO_SCRIPTS/mkiso.sh" --rootfs "$LFS" --output "$out"
}

cmd_all() {
	iso_out=$1
	run_step host deps_check --install || warn "host dependency install failed; continuing"
	run_step ports cmd_ports
	if [ ! -d "$LFS/usr/bin" ]; then
		run_step base install_base
	fi
	for g in $GROUPS; do
		build_group "$g" || die "group $g failed; re-run './apt.sh $g' after the fix"
	done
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
		choice=$(tui_menu "StormFS apt build menu - target: $LFS" \
			status   "show finished / failed steps" \
			host     "check host tools" \
			ports    "write the deb ports" \
			deps     "show the resolved build order" \
			base     "run the LFS base build" \
			repo     "prepare the local repository" \
			pm       "build dpkg and apt" \
			x11      "build Xorg, GTK3 and dbus" \
			multilib "build the 32-bit runtime" \
			desktop  "build XFCE" \
			slfs     "build the Supplemental LFS set" \
			iso      "build the ISO" \
			all      "do everything" \
			quit     "leave" ) || return 0
		case $choice in
			status)   state_summary ;;
			host)     deps_report; deps_check ;;
			ports)    cmd_ports ;;
			deps)     cmd_deps "$(tui_input 'group (empty for the check)' '')" ;;
			base)     cmd_base "$(tui_input 'LFS stage' 2)" ;;
			repo)     cmd_repo ;;
			pm)       build_group pm ;;
			x11)      cmd_check; build_group x11 ;;
			multilib) MULTILIB=1 build_group multilib ;;
			desktop)  cmd_check; build_group desktop ;;
			slfs)     build_group slfs ;;
			iso)      cmd_iso "$(tui_input 'ISO path' "$ISO_DIR/stormfs-apt-$(date +%Y%m%d).iso")" ;;
			all)      cmd_all ;;
			quit)     return 0 ;;
			*)        ;;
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
	check)     cmd_check ;;
	base)      shift; cmd_base "$@" ;;
	ports)     cmd_ports ;;
	deps)      shift; cmd_deps "$@" ;;
	repo)      cmd_repo ;;
	pm)        build_group pm ;;
	x11)       build_group x11 ;;
	multilib)  MULTILIB=1 build_group multilib ;;
	desktop)   build_group desktop ;;
	slfs)      build_group slfs ;;
	iso)       shift; cmd_iso "$@" ;;
	all)       shift; cmd_all "$@" ;;
	clean)
		if tui_yesno "remove work/, state/ and logs/ under $APT_ROOT?"; then
			rm -rf "$WORK" "$STATE" "$LOGS"
			ok "cleaned"
		fi
		;;
	help|-h|--help) usage ;;
	*) usage; exit 1 ;;
esac
exit 0
