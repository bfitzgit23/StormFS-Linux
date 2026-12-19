#!/bin/sh
# Shared helpers for blfs-scripts.  Sourced, never executed.
#
# Conventions (used by every script here):
#   * every build step is recorded in $STATE as "<step>=ok"
#   * every package log is $LOGS/<stage>/<name>.log
#   * a step that fails leaves a "<step>=fail" line and a .log; fix, then re-run
#     the same command and only the unfinished steps run again
#   * nothing here needs sudo for reads; only "install" steps need root
#
# POSIX sh, no bash-only syntax, so it also runs on a minimal host.

BLFS_VERSION=${BLFS_VERSION:-0.1.0}

# The build root, that is the blfs-scripts directory, never the caller's $0.
#
# blfs.sh sets BLFS_SCRIPTS_DIR before it sources this file.  Do not fall back
# to "dirname $0": a sourced file keeps the caller's $0, so under dash (Debian,
# Ubuntu) that gave the repository root and every path below it (work, state,
# logs, manifest, pkgs, calamares, iso) pointed one directory too high.  Use
# BASH_SOURCE when it exists, and the parent of lib/ otherwise.
if [ -n "${BLFS_SCRIPTS_DIR:-}" ]; then
	BLFS_ROOT=$(cd "$BLFS_SCRIPTS_DIR" 2>/dev/null && pwd)
elif [ -n "${BASH_SOURCE:-}" ]; then
	BLFS_ROOT=$(cd "$(dirname "$BASH_SOURCE")/.." 2>/dev/null && pwd)
else
	_common_dir=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
	case $_common_dir in
		*/lib) BLFS_ROOT=$(cd "$_common_dir/.." && pwd) ;;
		*)     BLFS_ROOT=$_common_dir ;;
	esac
fi

# Last resort: a shell without BASH_SOURCE and without the hint (dash doing
# ". lib/common.sh" by hand) leaves only $PWD to go on.
if [ -z "$BLFS_ROOT" ] || [ ! -f "$BLFS_ROOT/manifest/blfs.conf" ]; then
	for _cand in "$PWD/blfs-scripts" "$PWD" "$PWD/.."; do
		if [ -f "$_cand/manifest/blfs.conf" ]; then
			BLFS_ROOT=$(cd "$_cand" && pwd)
			break
		fi
	done
fi

if [ -z "$BLFS_ROOT" ] || [ ! -f "$BLFS_ROOT/manifest/blfs.conf" ]; then
	printf 'blfs-scripts: cannot find the build root (looked for manifest/blfs.conf in %s)\n' "${BLFS_ROOT:-?}" >&2
	printf 'blfs-scripts: run blfs.sh from its own directory, or set BLFS_SCRIPTS_DIR\n' >&2
	exit 1
fi

WORK=${WORK:-$BLFS_ROOT/work}
STATE=${STATE:-$BLFS_ROOT/state}
LOGS=${LOGS:-$BLFS_ROOT/logs}
CACHE=${CACHE:-$BLFS_ROOT/cache}
MANIFEST=${MANIFEST:-$BLFS_ROOT/manifest}
ISO_DIR=${ISO_DIR:-$BLFS_ROOT/iso}
PKGS=$BLFS_ROOT/pkgs
CALAMARES=$BLFS_ROOT/calamares

export BLFS_ROOT WORK STATE LOGS CACHE MANIFEST ISO_DIR

# Target rootfs: the LFS system that lfs-scripts built.
#
# Always absolute.  The chroot, mkpkg and the ISO builder all take this path as
# given, so a relative LFS=../lfs would break after the first cd.
LFS=${LFS:-/mnt/lfs}
case $LFS in
	/*) ;;
	*)  LFS=$(pwd)/$LFS ;;
	esac
# /mnt/lfs/ -> /mnt/lfs and /mnt/../mnt/lfs -> /mnt/lfs, once it exists
[ -d "$LFS" ] && LFS=$(cd "$LFS" && pwd)
export LFS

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

# The base directory layout.  ../lfs-scripts/layout.sh creates $LFS and the
# FHS tree of LFS chapter 7 (it needs root).  A freshly formatted partition is
# empty, so need_target calls need_layout first: the first command on a clean
# mount makes the tree, then says what to build in it.
LAYOUT_SCRIPT=${LAYOUT_SCRIPT:-$BLFS_ROOT/../lfs-scripts/layout.sh}

create_layout() {
	[ -f "$LAYOUT_SCRIPT" ] ||
		die "no $LAYOUT_SCRIPT (lfs-scripts/ must sit next to blfs-scripts/)"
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
NET_LIB=${NET_LIB:-$BLFS_ROOT/../scripts/net.sh}
if [ -f "$NET_LIB" ]; then
	. "$NET_LIB"
fi

# The target must exist and the caller must be root: every build step writes
# into $LFS through a chroot.  One clear message beats a failed mount.
need_target() {
	need_root "$1 (target $LFS)"
	need_layout
	[ -x "$LFS/usr/bin/env" ] ||
		die "the layout is ready at $LFS; run './blfs.sh base' to build the base system (or set LFS=...)"
	return 0
}
need_user() { is_root && die "$1 must not run as root"; return 0; }

# ------------------------------------------------------------- state file ----
_state_init() {
	mkdir -p "$STATE" "$LOGS" "$CACHE"
	[ -f "$STATE/build.state" ] || : > "$STATE/build.state"
}

# step state: done | fail | running
step_state() {
	[ -f "$STATE/build.state" ] || return 1
	sed -n "s/^$1=//p" "$STATE/build.state" | tail -n1
}

step_begin() {
	_state_init
	# drop the old record, then write "running" so an interrupted step is visible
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

# Run one step with resume support.  $1 = step id, rest = command.
# FORCE=1 rebuilds steps that are already ok.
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

# ------------------------------------------------------------- pam files -----
# The target can still have the upstream shadow /etc/pam.d/su and passwd files
# from an older base build.  They include system-auth, which has no account or
# password lines, so su and passwd stop with "Permission denied".  lfs-scripts
# repairs these files before every package; do the same here.
_pam_su_ok() {
	grep -qs 'include[[:space:]]\{1,\}system-account' "$LFS/etc/pam.d/su"
}

_pam_su_fix() {
	_pam_su_ok && return 0
	echo "--> repair: /etc/pam.d/su has no 'account include system-account'"
	mkdir -p "$LFS/etc/pam.d" || return 1
	if [ -f "$LFS/etc/pam.d/su" ]; then
		mkdir -p "$LFS/root" &&
			cp -f "$LFS/etc/pam.d/su" "$LFS/root/pam.d-su.old" || return 1
	fi
	cat > "$LFS/etc/pam.d/su" <<'PAM_SU_EOF'
# Begin /etc/pam.d/su

# always allow root
auth      sufficient  pam_rootok.so

# Allow users in the wheel group to execute su without a password
# disabled by default
#auth      sufficient  pam_wheel.so trust use_uid

# include system auth settings
auth      include     system-auth

# limit su to users in the wheel group
# disabled by default
#auth      required    pam_wheel.so use_uid

# include system account settings
account   include     system-account

# Set default environment variables for the service user
session   required    pam_env.so

# include system session settings
session   include     system-session

# End /etc/pam.d/su
PAM_SU_EOF
	chmod 644 "$LFS/etc/pam.d/su" || return 1
	chown 0:0 "$LFS/etc/pam.d/su" 2>/dev/null || true
	_pam_su_ok
}

_pam_system_password_ok() {
	grep -qs 'pam_pwquality\.so' "$LFS/etc/pam.d/system-password" &&
		grep -qs 'yescrypt' "$LFS/etc/pam.d/system-password"
}

_pam_system_password_fix() {
	_pam_system_password_ok && return 0
	echo "--> repair: /etc/pam.d/system-password is not the book's stack"
	mkdir -p "$LFS/etc/pam.d" || return 1
	if [ -f "$LFS/etc/pam.d/system-password" ]; then
		mkdir -p "$LFS/root" &&
			cp -f "$LFS/etc/pam.d/system-password" "$LFS/root/pam.d-system-password.old" || return 1
	fi
	cat > "$LFS/etc/pam.d/system-password" <<'PAM_SYSPW_EOF'
# Begin /etc/pam.d/system-password

# check new passwords for strength (man pam_pwquality)
password  required    pam_pwquality.so   authtok_type=UNIX retry=1 difok=1 \
                                         minlen=8 dcredit=0 ucredit=0 \
                                         lcredit=0 ocredit=0 minclass=1 \
                                         maxrepeat=0 maxsequence=0 \
                                         maxclassrepeat=0 gecoscheck=0 \
                                         dictcheck=1 usercheck=1 \
                                         enforcing=1 badwords="" \
                                         dictpath=/usr/lib/cracklib/pw_dict

# use yescrypt hash for encryption, use shadow, and try to use any
# previously defined authentication token (chosen password) set by any
# prior module.
password  required    pam_unix.so        yescrypt shadow try_first_pass

# End /etc/pam.d/system-password
PAM_SYSPW_EOF
	chmod 644 "$LFS/etc/pam.d/system-password" || return 1
	chown 0:0 "$LFS/etc/pam.d/system-password" 2>/dev/null || true
	_pam_system_password_ok
}

_pam_passwd_ok() {
	grep -qs 'password[[:space:]]\{1,\}include[[:space:]]\{1,\}system-password' \
		"$LFS/etc/pam.d/passwd"
}

_pam_passwd_fix() {
	_pam_passwd_ok && return 0
	echo "--> repair: /etc/pam.d/passwd does not include system-password"
	mkdir -p "$LFS/etc/pam.d" || return 1
	if [ -f "$LFS/etc/pam.d/passwd" ]; then
		mkdir -p "$LFS/root" &&
			cp -f "$LFS/etc/pam.d/passwd" "$LFS/root/pam.d-passwd.old" || return 1
	fi
	cat > "$LFS/etc/pam.d/passwd" <<'PAM_PASSWD_EOF'
# Begin /etc/pam.d/passwd

password  include     system-password

# End /etc/pam.d/passwd
PAM_PASSWD_EOF
	chmod 644 "$LFS/etc/pam.d/passwd" || return 1
	chown 0:0 "$LFS/etc/pam.d/passwd" 2>/dev/null || true
	_pam_passwd_ok
}

# The repaired su and passwd include system-account, system-auth and
# system-session.  If one of those files is missing or has no line for its
# stack, PAM sees an empty stack and returns "Permission denied" again.
_pam_system_files_ok() {
	grep -qs 'account[[:space:]]\{1,\}required[[:space:]]\{1,\}pam_unix\.so' \
		"$LFS/etc/pam.d/system-account" &&
	grep -qs 'auth[[:space:]]\{1,\}required[[:space:]]\{1,\}pam_unix\.so' \
		"$LFS/etc/pam.d/system-auth" &&
	grep -qs 'session[[:space:]]\{1,\}required[[:space:]]\{1,\}pam_unix\.so' \
		"$LFS/etc/pam.d/system-session"
}

_pam_system_files_fix() {
	_pam_system_files_ok && return 0
	echo "--> repair: /etc/pam.d/system-* files are missing or incomplete"
	mkdir -p "$LFS/etc/pam.d" "$LFS/root" || return 1
	for _f in system-account system-auth system-session; do
		if [ -f "$LFS/etc/pam.d/$_f" ]; then
			cp -f "$LFS/etc/pam.d/$_f" "$LFS/root/pam.d-$_f.old" || return 1
		fi
	done
	cat > "$LFS/etc/pam.d/system-account" <<'PAM_SYSACCT_EOF'
# Begin /etc/pam.d/system-account

account   required    pam_unix.so

# End /etc/pam.d/system-account
PAM_SYSACCT_EOF
	cat > "$LFS/etc/pam.d/system-auth" <<'PAM_SYSAUTH_EOF'
# Begin /etc/pam.d/system-auth

auth      optional    pam_cap.so
auth      required    pam_unix.so

# End /etc/pam.d/system-auth
PAM_SYSAUTH_EOF
	cat > "$LFS/etc/pam.d/system-session" <<'PAM_SYSSESS_EOF'
# Begin /etc/pam.d/system-session

session   required    pam_unix.so

# End /etc/pam.d/system-session
PAM_SYSSESS_EOF
	chmod 644 "$LFS/etc/pam.d/system-account" \
		"$LFS/etc/pam.d/system-auth" \
		"$LFS/etc/pam.d/system-session" || return 1
	chown 0:0 "$LFS/etc/pam.d/system-account" \
		"$LFS/etc/pam.d/system-auth" \
		"$LFS/etc/pam.d/system-session" 2>/dev/null || true
	_pam_system_files_ok
}

_pam_repair() {
	_pam_su_fix || return 1
	_pam_system_password_fix || return 1
	_pam_passwd_fix || return 1
	_pam_system_files_fix || return 1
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
	# /dev/pts and /dev/shm come with the /dev bind on most hosts
}

_umounts() {
	for m in run sys proc dev; do
		mountpoint -q "$LFS/$m" && umount "$LFS/$m" 2>/dev/null
	done
	return 0
}

# Run a command inside the target system.
in_target() {
	chroot "$LFS" /usr/bin/env -i \
		HOME=/root TERM="${TERM:-dumb}" PS1='(blfs) # ' \
		PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
		LANG=C LC_ALL=C \
		MAKEFLAGS="${MAKEFLAGS:--j$(nproc 2>/dev/null || echo 4)}" \
		/bin/sh -e -c "$*"
}

# --------------------------------------------------------------- logging -----
# log_run <logfile> <command...>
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
