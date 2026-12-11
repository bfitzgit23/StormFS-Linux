#!/bin/sh
# Shared helpers for apt-scripts.  Sourced, never executed.
#
# The same conventions as ../blfs-scripts/lib/common.sh:
#   * every build step is recorded in $STATE as "<step>=ok"
#   * every package log is $LOGS/<stage>/<name>.log
#   * a failed step leaves "<step>=fail" and a log; fix, then re-run the same
#     command and only the unfinished steps run again
#
# The difference is the package manager: packages are .deb files built with
# dpkg-deb and installed with apt-get, not PKGBUILDs built with makepkg.
#
# POSIX sh, no bash-only syntax.

APT_VERSION=${APT_VERSION:-0.1.0}

# The build root, that is the apt-scripts directory, never the caller's $0.
if [ -n "${APT_SCRIPTS_DIR:-}" ]; then
	APT_ROOT=$(cd "$APT_SCRIPTS_DIR" 2>/dev/null && pwd)
elif [ -n "${BASH_SOURCE:-}" ]; then
	APT_ROOT=$(cd "$(dirname "$BASH_SOURCE")/.." 2>/dev/null && pwd)
else
	_d=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
	case $_d in
		*/lib) APT_ROOT=$(cd "$_d/.." && pwd) ;;
		*)     APT_ROOT=$_d ;;
	esac
fi

if [ -z "$APT_ROOT" ] || [ ! -f "$APT_ROOT/manifest/blfs.conf" ]; then
	for _cand in "$PWD/apt-scripts" "$PWD" "$PWD/.."; do
		if [ -f "$_cand/manifest/blfs.conf" ]; then
			APT_ROOT=$(cd "$_cand" && pwd)
			break
		fi
	done
fi

if [ -z "$APT_ROOT" ] || [ ! -f "$APT_ROOT/manifest/blfs.conf" ]; then
	printf 'apt-scripts: cannot find the build root (looked for manifest/blfs.conf)\n' >&2
	printf 'apt-scripts: run apt.sh from its own directory, or set APT_SCRIPTS_DIR\n' >&2
	exit 1
fi

WORK=${WORK:-$APT_ROOT/work}
STATE=${STATE:-$APT_ROOT/state}
LOGS=${LOGS:-$APT_ROOT/logs}
CACHE=${CACHE:-$APT_ROOT/cache}
MANIFEST=${MANIFEST:-$APT_ROOT/manifest}
ISO_DIR=${ISO_DIR:-$APT_ROOT/iso}
PKGS=$APT_ROOT/pkgs

# Package tables (name|version|url|sha256|depends|...) are shared with the
# pacman tree: one row describes one tarball, and both packagers use it.  Only
# the packaging step differs, so the versions never drift apart.
SHARED_MANIFEST=${SHARED_MANIFEST:-$APT_ROOT/../blfs-scripts/manifest}
ISO_SCRIPTS=${ISO_SCRIPTS:-$APT_ROOT/../blfs-scripts/iso}

export APT_ROOT WORK STATE LOGS CACHE MANIFEST ISO_DIR SHARED_MANIFEST

# Target rootfs: the LFS system that lfs-scripts built.
LFS=${LFS:-/mnt/lfs}
case $LFS in
	/*) ;;
	*)  LFS=$(pwd)/$LFS ;;
esac
[ -d "$LFS" ] && LFS=$(cd "$LFS" && pwd)
export LFS

# The base directory layout.  ../lfs-scripts/layout.sh creates $LFS and the
# FHS tree of LFS chapter 7 (it needs root).  A freshly formatted partition is
# empty, so need_target calls need_layout first: the first command on a clean
# mount makes the tree, then says what to build in it.
LAYOUT_SCRIPT=${LAYOUT_SCRIPT:-$APT_ROOT/../lfs-scripts/layout.sh}

create_layout() {
	[ -f "$LAYOUT_SCRIPT" ] ||
		die "no $LAYOUT_SCRIPT (lfs-scripts/ must sit next to apt-scripts/)"
	need_root "creating the target layout ($LFS)"
	sh "$LAYOUT_SCRIPT" --target "$LFS" || die "the target layout failed: $LFS"
}

has_layout() {
	[ -d "$LFS/etc" ] && [ -d "$LFS/usr/share" ] && [ -d "$LFS/var/log" ]
}

need_layout() {
	has_layout && return 0
	create_layout
}

# The network helpers are one file for the three trees: retries, resume, Wi-Fi
# power saving off and link recovery.  Without it fetch() falls back to wget,
# then to curl.
NET_LIB=${NET_LIB:-$APT_ROOT/../scripts/net.sh}
if [ -f "$NET_LIB" ]; then
	. "$NET_LIB"
fi

# The local apt repository, as seen from inside the target.
APT_REPO=${APT_REPO:-/srv/apt/repo}
export APT_REPO

# ---------------------------------------------------------------- output -----
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
	_c_red=$(printf '\033[31m')
	_c_grn=$(printf '\033[32m')
	_c_yel=$(printf '\033[33m')
	_c_blu=$(printf '\033[34m')
	_c_off=$(printf '\033[0m')
else
	_c_red= _c_grn= _c_yel= _c_blu= _c_off=
fi

msg()  { printf '%s->%s %s\n' "$_c_blu" "$_c_off" "$*"; }
ok()   { printf '%s ok %s %s\n' "$_c_grn" "$_c_off" "$*"; }
skip() { printf '%sskip%s %s\n' "$_c_yel" "$_c_off" "$*"; }
warn() { printf '%swarn%s %s\n' "$_c_yel" "$_c_off" "$*" >&2; }
err()  { printf '%sERR %s %s\n' "$_c_red" "$_c_off" "$*" >&2; }

die() { err "$*"; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

is_root() { [ "$(id -u)" = 0 ]; }
need_root() { is_root || die "$1 must run as root (use sudo)"; }

need_target() {
	need_root "$1 (target $LFS)"
	need_layout
	[ -x "$LFS/usr/bin/env" ] ||
		die "the layout is ready at $LFS; run './apt.sh base' to build the base system (or set LFS=...)"
	return 0
}

# ------------------------------------------------------------- state file ----
_state_init() {
	mkdir -p "$STATE" "$LOGS" "$CACHE"
	[ -f "$STATE/build.state" ] || : > "$STATE/build.state"
}

step_state() {
	[ -f "$STATE/build.state" ] || return 1
	sed -n "s/^$1=//p" "$STATE/build.state" | tail -n1
}

step_begin() {
	_state_init
	sed -i "/^$1=/d" "$STATE/build.state" 2>/dev/null || \
		grep -v "^$1=" "$STATE/build.state" > "$STATE/build.state.tmp" && \
		mv "$STATE/build.state.tmp" "$STATE/build.state"
	echo "$1=running" >> "$STATE/build.state"
}

step_done() {
	sed -i "/^$1=/d" "$STATE/build.state" 2>/dev/null || true
	echo "$1=ok" >> "$STATE/build.state"
}

step_fail() {
	sed -i "/^$1=/d" "$STATE/build.state" 2>/dev/null || true
	echo "$1=fail" >> "$STATE/build.state"
}

step_is_done() {
	[ "$(step_state "$1")" = ok ]
}

# run_step <id> <command...> - skip finished steps unless FORCE=1
run_step() {
	id=$1; shift
	if step_is_done "$id" && [ "${FORCE:-0}" != 1 ]; then
		skip "$id (done, FORCE=1 to redo)"
		return 0
	fi
	step_begin "$id"
	if "$@"; then
		step_done "$id"
		ok "$id"
	else
		rc=$?
		step_fail "$id"
		err "$id failed (log: ${LOGS:-logs}/ , rc=$rc)"
		err "fix the cause, then run the same command again: finished steps are skipped"
		return "$rc"
	fi
}

# --------------------------------------------------------------- chroot ------
_mounts() {
	for m in dev proc sys run; do
		[ -d "$LFS/$m" ] || mkdir -p "$LFS/$m"
	done
	mountpoint -q "$LFS/dev"  || mount --bind /dev "$LFS/dev"
	mountpoint -q "$LFS/proc" || mount -t proc proc "$LFS/proc"
	mountpoint -q "$LFS/sys"  || mount -t sysfs sysfs "$LFS/sys"
	mountpoint -q "$LFS/run"  || mount -t tmpfs tmpfs "$LFS/run"
}

_umounts() {
	for m in run sys proc dev; do
		mountpoint -q "$LFS/$m" && umount "$LFS/$m" 2>/dev/null
	done
	return 0
}

in_target() {
	chroot "$LFS" /usr/bin/env -i \
		HOME=/root TERM="${TERM:-dumb}" PS1='(apt) # ' \
		PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
		LANG=C LC_ALL=C \
		MAKEFLAGS="${MAKEFLAGS:--j$(nproc 2>/dev/null || echo 4)}" \
		DEBIAN_FRONTEND=noninteractive \
		/bin/sh -e -c "$*"
}

# --------------------------------------------------------------- logging -----
log_run() {
	logf=$1; shift
	mkdir -p "$(dirname "$logf")"
	{ printf '# %s\n# cwd: %s\n\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$(pwd)"; } > "$logf"
	if "$@" >> "$logf" 2>&1; then
		return 0
	fi
	tail -n 40 "$logf" >&2
	return 1
}

# -------------------------------------------------------------- downloads ----
fetch() { # fetch <url> <dest>
	u=$1; d=$2
	[ -s "$d" ] && return 0
	mkdir -p "$(dirname "$d")"
	msg "download $(basename "$d")"
	if command -v net_download >/dev/null 2>&1; then
		net_download "$u" "$d" || die "download failed after retries: $u"
		return 0
	fi
	if have wget; then
		wget -c --tries=3 --waitretry=5 --connect-timeout=30 --read-timeout=60 \
			-O "$d.part" "$u" && mv "$d.part" "$d"
	elif have curl; then
		curl -fL --retry 3 --connect-timeout 20 --continue-at - -o "$d.part" "$u" &&
			mv "$d.part" "$d"
	else
		die "need wget or curl to download $u"
	fi
}

# ---------------------------------------------------------------- summary ----
state_summary() {
	_state_init
	printf '%-44s %s\n' "step" "state"
	sed 's/=/\t/' "$STATE/build.state" | while IFS="$(printf '\t')" read -r k v; do
		printf '%-44s %s\n' "$k" "$v"
	done
}
