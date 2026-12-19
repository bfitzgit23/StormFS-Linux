#!/bin/sh
# Shared helpers for lfs-scripts.  Sourced, never executed.
#
# The same split as ../apt-scripts/lib/common.sh and
# ../blfs-scripts/lib/common.sh: the driver (bootstrap.sh) holds the stages,
# this file holds the plumbing, so a stage reads as a short list of steps.
#
#   paths            LFS_ROOT, STEPS, PKGS, FILES, SRC_LIST, LFS, SOURCES
#   output           die
#   who may run      need_root, need_user
#   network          ../scripts/net.sh, plus _dl as its one call site
#   downloads        _download, _tarball, _unpack
#   target           _chroot, _mountfs, _umountfs, _seed_target,
#                    _install_pkgs
#
# POSIX sh, no bash-only syntax: the driver runs under dash on Debian.

# The tree root, that is the lfs-scripts directory, never the caller's $0.
# A sourced file keeps the caller's $0, so under dash (Debian, Ubuntu)
# "dirname $0" gives whatever started the shell.  Use the hint the driver
# sets, then BASH_SOURCE, then the parent of lib/.
if [ -n "${LFS_SCRIPTS_DIR:-}" ]; then
	LFS_ROOT=$(cd "$LFS_SCRIPTS_DIR" 2>/dev/null && pwd)
elif [ -n "${BASH_SOURCE:-}" ]; then
	LFS_ROOT=$(cd "$(dirname "$BASH_SOURCE")/.." 2>/dev/null && pwd)
else
	_lib_dir=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
	case $_lib_dir in
		*/lib) LFS_ROOT=$(cd "$_lib_dir/.." && pwd) ;;
		*)     LFS_ROOT=$_lib_dir ;;
	esac
fi

# Last resort: only $PWD to go on.
if [ -z "$LFS_ROOT" ] || [ ! -f "$LFS_ROOT/steps/chapter08.order" ]; then
	for _cand in "$PWD/lfs-scripts" "$PWD" "$PWD/.."; do
		if [ -f "$_cand/steps/chapter08.order" ]; then
			LFS_ROOT=$(cd "$_cand" && pwd)
			break
		fi
	done
fi

if [ -z "$LFS_ROOT" ] || [ ! -f "$LFS_ROOT/steps/chapter08.order" ]; then
	printf 'lfs-scripts: cannot find the tree root (looked for steps/chapter08.order)\n' >&2
	printf 'lfs-scripts: run bootstrap.sh from its own directory, or set LFS_SCRIPTS_DIR\n' >&2
	exit 1
fi

STEPS=$LFS_ROOT/steps
PKGS=$LFS_ROOT/pkgs
FILES=$LFS_ROOT/files
SRC_LIST=$FILES/sources.list

# Target rootfs.  Always absolute: the chroot and the per-package builds take
# this path as given, so a relative LFS=../lfs would break after the first cd.
LFS=${LFS:-/mnt/lfs}
case $LFS in
	/*) ;;
	*)  LFS=$(pwd)/$LFS ;;
esac
export LFS
SOURCES=$LFS/sources

# ---------------------------------------------------------------- output -----
die() { echo "lfs-scripts: $*" >&2; exit 1; }

need_root() { [ "$(id -u)" = 0 ] || die "$1 must run as root"; }
need_user() { [ "$(id -u)" != 0 ] || die "$1 must not run as root"; }

# ------------------------------------------------------------- lfs user ----
# Chapter 4 of the book builds the temporary toolchain as an unprivileged
# user, so a mistake in chapters 5 and 6 cannot damage the host.  That user is
# "lfs"; the toolchain stage switches to it and runs every step there.
_lfs_home() { getent passwd lfs 2>/dev/null | cut -d: -f6; }
_have_lfs_user() { id -u lfs >/dev/null 2>&1; }

# _make_lfs_user - create the group and the user, and give it the sources
_make_lfs_user() {
	need_root "creating the lfs user"
	getent group lfs >/dev/null 2>&1 || groupadd lfs ||
		die "groupadd lfs failed"
	_have_lfs_user || useradd -s /bin/bash -g lfs -m -k /dev/null lfs ||
		die "useradd lfs failed"
	_have_lfs_user || die "the lfs user is still missing"
	mkdir -p "$SOURCES" "$LFS/tools"
	# lfs unpacks and builds in $LFS/sources and writes $LFS/tools.
	chown -R lfs:lfs "$LFS/tools" "$SOURCES" || die "cannot give $LFS/tools and $SOURCES to lfs"
	# Chapters 5 and 6 install into the target as lfs (glibc into /usr, the
	# loader links into /lib64, /bin/sh into /bin), so hand over the parts
	# they write.  _base turns them back to root:root before the chroot, as
	# the book's changingowner step does.
	for _d in usr lib lib64 bin sbin etc var; do
		[ -e "$LFS/$_d" ] || continue
		chown -R lfs:lfs "$LFS/$_d" || die "cannot give $LFS/$_d to lfs"
	done
	echo "lfs user ready, home $(_lfs_home)"
}

# _as_lfs <command> - run one shell command as lfs.
#
# The command runs with $LFS, $LFS_TGT, $MAKEFLAGS and a PATH that starts in
# $LFS/tools/bin.  When the caller already is lfs it runs in place; otherwise
# it needs root, because switching user does.  The command goes through a
# small file, so quoting inside it cannot break the switch.
_as_lfs() {
	_runner=$(mktemp "${TMPDIR:-/tmp}/lfs-step.XXXXXX") || die "mktemp failed"
	{
		echo '#!/bin/sh'
		echo 'set -e'
		printf '%s\n' "$1"
	} > "$_runner" || die "cannot write $_runner"
	if [ "$(id -un)" = lfs ]; then
		PATH="$LFS/tools/bin:$PATH" sh "$_runner"
		_rc=$?
	else
		need_root "running a build step as lfs"
		_have_lfs_user || die "the lfs user is missing; run 'user' first"
		chmod 0755 "$_runner"
		chown lfs "$_runner" 2>/dev/null || true
		su lfs -s /bin/sh -c "env LFS='$LFS' LFS_TGT='$LFS_TGT' MAKEFLAGS='$MAKEFLAGS' HOME='$(_lfs_home)' PATH='$LFS/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' sh '$_runner'"
		_rc=$?
	fi
	rm -f "$_runner"
	return $_rc
}

# ---------------------------------------------------------------- network ----
# The network helpers are one file for the three trees: retries, resume, Wi-Fi
# power saving off and link recovery.  Without it _dl falls back to wget, then
# to curl.
NET_LIB=${NET_LIB:-$LFS_ROOT/../scripts/net.sh}
if [ -f "$NET_LIB" ]; then
	. "$NET_LIB"
fi

# _dl <dest> <url> - one download with the shared helper, wget alone when
# ../scripts/net.sh is not next to this tree.  wget is the downloader, as the
# LFS book uses it; curl is the last resort.
_dl() {
	if command -v net_download >/dev/null 2>&1; then
		net_download "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -c --tries=3 --waitretry=5 --connect-timeout=30 --read-timeout=60 \
			-O "$1.part" "$2" && mv "$1.part" "$1"
	else
		curl -fL --retry 3 --connect-timeout 20 -o "$1" "$2"
	fi
}

# -------------------------------------------------------------- downloads ----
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
	# Release candidates arrive as .tar.gz from git.kernel.org, releases as
	# .tar.xz from the mirror.  bootstrap.sh sets KERNEL_EXT; keep a default for
	# the scripts that source this file on their own.
	KERNEL_EXT=${KERNEL_EXT:-tar.xz}
	if [ ! -f "$SOURCES/linux-$KERNEL.$KERNEL_EXT" ]; then
		echo "  linux-$KERNEL.$KERNEL_EXT"
		_dl "$SOURCES/linux-$KERNEL.$KERNEL_EXT" "$KERNEL_URL" || \
			die "download failed: $KERNEL_URL"
	fi
}

# Source archive for a build step, e.g. m4 -> m4-1.4.21.tar.xz
_tarball() {
	case $1 in
		binutils-pass1|binutils-pass2) ls "$SOURCES"/binutils-*.tar.* 2>/dev/null | head -n1 ;;
		gcc-pass1|gcc-pass2|libstdc++) ls "$SOURCES"/gcc-*.tar.* 2>/dev/null | head -n1 ;;
		linux-headers) echo "$SOURCES/linux-$KERNEL.${KERNEL_EXT:-tar.xz}" ;;
		flit-core) ls "$SOURCES"/flit_core-*.tar.* 2>/dev/null | head -n1 ;;
		*)
			# Compare the name without case, because some archives start with a
			# capital (Python-3.15.2.tar.xz), and skip documentation archives:
			# python-3.15.2-docs-html.tar.bz2 sorts first, unpacks to a directory
			# with no configure script, and the step then stops at
			# "./configure: No such file or directory".
			_a=$(ls "$SOURCES" 2>/dev/null | grep -i "^$1[-_.]" |
				grep -E '\.tar\.(xz|gz|bz2|lz|lzma|zst)$' |
				grep -v -e '-docs' -e '-doc\.' -e '-html' | head -n1) || :
			[ -n "$_a" ] || _a=$(ls "$SOURCES" 2>/dev/null |
				grep -i "^$1[-_.]" | grep -E '\.tar\.' | head -n1) || :
			[ -n "$_a" ] && printf '%s/%s\n' "$SOURCES" "$_a"
			true ;;
	esac
}

# _tar_root <archive> - the top directory the archive unpacks to
_tar_root() { tar -tf "$1" | head -n1 | cut -d/ -f1; }

_unpack() {
	tar=$1
	[ -f "$tar" ] || die "missing source: $tar"
	dir=$(_tar_root "$tar")
	[ -d "$SOURCES/$dir" ] || tar -xf "$tar" -C "$SOURCES"
	# An interrupted extract leaves the top directory there but empty, and the
	# step then builds in a directory with no configure script.
	if [ -z "$(ls -A "$SOURCES/$dir" 2>/dev/null | head -n1)" ]; then
		tar -xf "$tar" -C "$SOURCES"
	fi
	echo "$dir"
}

# ----------------------------------------------------------------- target ----
_chroot() {
	chroot "$LFS" /usr/bin/env -i \
		HOME=/root TERM=dumb PS1='(lfs chroot) # ' \
		PATH=/usr/bin:/usr/sbin MAKEFLAGS="$MAKEFLAGS_J" \
		/bin/sh -e -c "$1"
}

_mountfs() {
	[ -d "$LFS/dev" ] || mkdir -p "$LFS/dev"
	mountpoint -q "$LFS/dev" || mount --bind /dev "$LFS/dev"
	mountpoint -q "$LFS/proc" || mount -t proc proc "$LFS/proc"
	mountpoint -q "$LFS/sys" || mount -t sysfs sysfs "$LFS/sys"
	mountpoint -q "$LFS/run" || mount -t tmpfs tmpfs "$LFS/run"
}

_umountfs() {
	# A stage that stopped before its last step, or a second run of the
	# chapter 7 kernfs step, leaves mounts stacked on the same point.  One
	# plain umount then leaves the rest behind, and the next run mounts on top
	# of them.  -R unmounts what is nested (dev/pts, dev/shm) first; the loop
	# takes the layers off the same path.
	for m in run sys proc dev; do
		mountpoint -q "$LFS/$m" || continue
		while mountpoint -q "$LFS/$m"; do
			umount -R "$LFS/$m" 2>/dev/null || umount "$LFS/$m" || break
		done
	done
	true
}

# Copy the driver's helpers and the SysVinit/pacman files into the new system.
# fetch is makepkg's DLAGENTS agent: it must be there before chapter 7 writes
# /etc/makepkg.conf, and it calls curl until chapter 8 builds wget.
_seed_target() {
	mkdir -p "$LFS/sources/lfs-scripts"
	cp -a "$LFS_ROOT/steps" "$LFS_ROOT/pkgs" "$LFS_ROOT/files" \
		"$LFS/sources/lfs-scripts/"
	install -m755 "$FILES/mkpkg" "$LFS/usr/bin/mkpkg"
	install -m755 "$FILES/fetch" "$LFS/usr/bin/fetch"
	# makepkg in the chroot downloads a source or a patch that the driver did
	# not fetch, and without /etc/resolv.conf it stops on DNS.  Copy the host
	# file as a plain file: a symlink to /run/systemd/... points at nothing
	# inside the target.
	if [ -f /etc/resolv.conf ]; then
		rm -f "$LFS/etc/resolv.conf"
		cp -f /etc/resolv.conf "$LFS/etc/resolv.conf"
		chown root:root "$LFS/etc/resolv.conf"
		chmod 644 "$LFS/etc/resolv.conf"
	fi
	# curl is built --with-ca-path=/etc/ssl/certs, and ca-certificates comes
	# late in chapter 8.  bzip2, coreutils, kbd and others need their patches
	# before that, so give the chroot the host's certificates (real files, the
	# hash links included) while the target has none.  -L follows the host's
	# symlinks; the target keeps plain files.
	if [ -z "$(ls -A "$LFS/etc/ssl/certs" 2>/dev/null)" ] &&
		[ -d /etc/ssl/certs ]; then
		mkdir -p "$LFS/etc/ssl/certs"
		cp -aL /etc/ssl/certs/. "$LFS/etc/ssl/certs/" 2>/dev/null || true
		chown -R root:root "$LFS/etc/ssl/certs"
	fi
}

# _watch <name> <log> - says the step is alive while it builds.
#
# A package that writes nothing for HANG_MIN minutes (default 20) gets a
# warning; STEP_TIMEOUT (minutes) makes timeout kill it and fail the stage.
_watch() {
	_wn=$1
	_wl=$2
	_wp=-1
	_wi=0
	while :; do
		sleep "${WATCH_TICK:-60}" || return 0
		_wc=$(wc -c < "$_wl" 2>/dev/null | tr -d ' ') || _wc=0
		[ -n "$_wc" ] || _wc=0
		if [ "$_wc" = "$_wp" ]; then
			_wi=$((_wi + 1))
			_secs=$((_wi * ${WATCH_TICK:-60}))
			if [ "$_secs" -ge 60 ]; then
				_ago="$((_secs / 60)) min"
			else
				_ago="$_secs s"
			fi
			printf '    %s: no new output for %s (log %s bytes)\n' \
				"$_wn" "$_ago" "$_wc" >&2
			if [ "$_wi" -ge "${HANG_MIN:-20}" ]; then
				printf '    %s: WARNING, this looks stuck. Ctrl-C stops it; STEP_TIMEOUT=<minutes> does it for you\n' "$_wn" >&2
			fi
		else
			_wi=0
			_wp=$_wc
		fi
	done
}

# ------------------------------------------------------ resume and re-run ----
# One small file per finished step under $LFS/sources/state/<stage>/<name>.  It
# holds the cksum of the step script or of the PKGBUILD, so a file that changed
# is built again: a marker never hides an edit.  A failure overwrites it with
# the status, which _state_done reads as "not done".
_state_dir() { printf '%s/state' "$SOURCES"; }

_state_file() { printf '%s/%s/%s' "$(_state_dir)" "$1" "$2"; }

# _state_done <stage> <name> <file> - did this exact version finish already?
_state_done() {
	[ -f "$(_state_file "$1" "$2")" ] || return 1
	[ "$(cat "$(_state_file "$1" "$2")" 2>/dev/null)" = \
	  "$(cksum < "$3" 2>/dev/null)" ]
}

# _state_mark <stage> <name> <file> - a step finished
_state_mark() {
	mkdir -p "$(_state_dir)/$1" 2>/dev/null || return 0
	cksum < "$3" 2>/dev/null > "$(_state_file "$1" "$2")" || true
}

# _state_failed <stage> <name> <status> - a step did not finish
_state_failed() {
	mkdir -p "$(_state_dir)/$1" 2>/dev/null || return 0
	printf 'failed, status %s, %s\n' "$3" "$(date '+%F %T' 2>/dev/null)" \
		> "$(_state_file "$1" "$2")" 2>/dev/null || true
}

# _resume_on - skip finished steps?  AUTORESUME=0 builds them again.
_resume_on() { [ "${AUTORESUME:-1}" != 0 ]; }

# _keep_going - go on to the next package after a failure?
_keep_going() {
	case ${KEEP_GOING:-0} in
		1|yes|YES|true) return 0 ;;
	esac
	return 1
}

# _fail_add <name> - remember a failure for the report at the end of the stage
_fail_add() {
	_fails=${_fails:-}${_fails:+
}$1
	echo "lfs-scripts: $1 failed; KEEP_GOING=1, so the stage goes on" >&2
}

# _fail_report - list the packages that failed, and fail when there are any
_fail_report() {
	[ -n "${_fails:-}" ] || return 0
	echo >&2
	echo "these did not finish:" >&2
	printf '  %s\n' $_fails >&2
	echo "run the stage again: finished steps are skipped" >&2
	return 1
}

# _pkgfile <name> - the PKGBUILD the target builds, else the one in this tree
_pkgfile() {
	if [ -f "$SOURCES/lfs-scripts/pkgs/$1/PKGBUILD" ]; then
		printf '%s\n' "$SOURCES/lfs-scripts/pkgs/$1/PKGBUILD"
	else
		printf '%s\n' "$PKGS/$1/PKGBUILD"
	fi
}

# _reset_step_dirs <step-file> <build tree>
# A step that ran before leaves its `build` directory behind, and its first
# command is `mkdir -v build`, which then fails.  Remove the directories the
# step creates with that line, so a re-run starts clean.  Only names that look
# like a build directory are touched.
_reset_step_dirs() {
	_step=$1
	_wd=$2
	[ -f "$_step" ] && [ -d "$_wd" ] || return 0
	for _d in $(sed -n 's/^mkdir -v \([A-Za-z0-9._-]*\).*/\1/p' "$_step" 2>/dev/null); do
		case $_d in
			build|build-*|_build|Build) ;;
			*) continue ;;
		esac
		[ -e "$_wd/$_d" ] || continue
		echo "    removing $_wd/$_d from an earlier attempt"
		rm -rf "$_wd/$_d" || die "cannot remove $_wd/$_d"
	done
	return 0
}

# _run_pkg <name> <stage> - build and install one PKGBUILD in the chroot.
#
# The output goes to the screen and to /sources/logs/<name>.log inside the
# target.  `set +e` around the pipeline lets the marker line carry the real
# status, because tee exits 0 whatever happens; a non-zero status prints the
# tail and names the command that resumes just this package.
_run_pkg() {
	_pn=$1
	_pstage=${2:-2}
	_plog=$LFS/sources/logs/$_pn.log
	mkdir -p "$LFS/sources/logs"
	# mkpkg cleans its own build tree, so only the log needs a fresh start.
	: > "$_plog" 2>/dev/null || true
	_watch "$_pn" "$_plog" &
	_wpid=$!
	_chroot "set +e; { mkpkg /sources/lfs-scripts/pkgs/$_pn; echo \"__EXIT__ \$?\"; } 2>&1 | tee /sources/logs/$_pn.log; set -e" || true
	kill "$_wpid" 2>/dev/null || true
	wait "$_wpid" 2>/dev/null || true
	_wpid=
	_prc=$(sed -n 's/^__EXIT__ //p' "$_plog" 2>/dev/null | tail -n 1)
	if [ "$_prc" != 0 ]; then
		echo "--- last 20 lines of $_pn ---" >&2
		tail -n 20 "$_plog" >&2 || true
		_state_failed "$_pstage" "$_pn" "${_prc:-unknown}"
		if _keep_going; then
			return 1
		fi
		die "$_pn: build failed with status ${_prc:-unknown} (log: $_plog); resume with: $0 $_pstage $_pn"
	fi
	_state_mark "$_pstage" "$_pn" "$(_pkgfile "$_pn")"
}

# _clean_leftovers - empty $LFS of what an aborted stage 1 left behind, so a
# restore can unpack onto it.  It keeps sources/ (the downloads), lost+found/
# and the mount points it must not touch, and it prints every path it removes.
# An entry it does not know stops the restore: the caller has to look at it.
_clean_leftovers() {
	_n=0
	for _e in $(ls -A "$LFS" 2>/dev/null); do
		case $_e in
			sources|lost+found|dev|proc|sys|run|tmp) continue ;;
			tools)
				echo "removing $LFS/tools (temporary toolchain from stage 1)"
				rm -rf "$LFS/tools" || return 1
				_n=$((_n + 1))
				;;
			boot)
				# A kernel on the old disk is the one thing not to throw away.
				if ls "$LFS"/boot/vmlinuz-* >/dev/null 2>&1; then
					echo "keeping $LFS/boot (it holds a kernel)"
				else
					echo "removing $LFS/boot (empty leftover of an aborted build)"
					rm -rf "$LFS/boot" || return 1
					_n=$((_n + 1))
				fi
				;;
			usr|etc|var|lib|lib64|bin|sbin|opt|home|root|mnt|srv|media)
				echo "removing $LFS/$_e (leftover of an aborted build)"
				rm -rf "$LFS/$_e" || return 1
				_n=$((_n + 1))
				;;
			*)
				echo "refusing: unexpected entry $LFS/$_e" >&2
				return 1
				;;
		esac
	done
	echo "cleaned $_n entr(y/ies) from $LFS"
	return 0
}

# _pkg_installed <name> - is the package already in the target's pacman db?
# pacman keeps one directory per installed package in /var/lib/pacman/local.
_pkg_installed() {
	ls -d "$LFS/var/lib/pacman/local/$1"-*/ >/dev/null 2>&1
}

# The merged /usr layout keeps /bin, /lib and /sbin as links.  A package that
# owns a file below one of them makes pacman replace the link with a real
# directory, and a later build then stops with
# "env: '/bin/sh': No such file or directory".
_layout_links_ok() {
	for _layout_l in bin lib sbin; do
		[ -L "$LFS/$_layout_l" ] || return 1
	done
	return 0
}

# The book's /etc/pam.d/su has "account include system-account".  shadow ships
# its own su file, and pacman keeps /etc/pam.d/su as a backup file, so the
# wrong copy can survive a shadow reinstall.  Without the account line the
# account stack is empty, pam_acct_mgmt returns "ignore", and every su run
# prints "Authentication failure" (root then ignores it and the command
# still runs).  _pam_su_fix writes the book's file back when it is missing.
_pam_su_ok() {
	grep -qs 'include[[:space:]]\{1,\}system-account' "$LFS/etc/pam.d/su"
}

_pam_su_fix() {
	_pam_su_ok && return 0
	echo "==> repair: /etc/pam.d/su has no 'account include system-account'"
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

# The book's /etc/pam.d/system-password uses pam_pwquality and pam_unix with
# yescrypt.  linux-pam used to ship an older sha512 stack under the same
# name, and pacman kept it as a backup file, so the sha512 file stayed in
# place.  Put the book's stack back when the pwquality line is missing.
_pam_system_password_ok() {
	grep -qs 'pam_pwquality\.so' "$LFS/etc/pam.d/system-password" &&
		grep -qs 'yescrypt' "$LFS/etc/pam.d/system-password"
}

_pam_system_password_fix() {
	_pam_system_password_ok && return 0
	echo "==> repair: /etc/pam.d/system-password is not the book's stack"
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

# shadow's make install writes its own /etc/pam.d/passwd with
# "password include system-auth", and system-auth has no password line.
# The password stack is then empty and passwd returns "Permission denied".
# The book's file includes system-password instead.
_pam_passwd_ok() {
	grep -qs 'password[[:space:]]\{1,\}include[[:space:]]\{1,\}system-password' \
		"$LFS/etc/pam.d/passwd"
}

_pam_passwd_fix() {
	_pam_passwd_ok && return 0
	echo "==> repair: /etc/pam.d/passwd does not include system-password"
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

# _install_pkgs <list> [--skip-installed]
# The flag is for stages that finish a target which may already hold some of
# the packages, such as chapter 9 after a restore.  Without it every package
# in the list is built: stage 3 rebuilds what is already installed.
_install_pkgs() {
	list=$1
	if ! _layout_links_ok; then
		echo "layout repair: /bin, /lib or /sbin is not a link"
		sh "$LFS_ROOT/layout.sh" || return 1
	fi
	while read -r name; do
		[ -n "$name" ] || continue
		if [ -n "${LFS_ONE:-}" ] && [ "$LFS_ONE" != "$name" ]; then
			continue
		fi
		[ -f "$LFS/sources/lfs-scripts/pkgs/$name/PKGBUILD" ] || \
			{ echo "skip $name (no PKGBUILD)"; continue; }
		if [ "${2:-}" = --skip-installed ] && _pkg_installed "$name"; then
			echo "skip $name (already installed in $LFS)"
			continue
		fi
		# Autoresume: a package that finished in an earlier run of this
		# stage, with the same PKGBUILD, is not built again.
		if [ -z "${LFS_ONE:-}" ] && _resume_on &&
		   _state_done "${_PKG_STAGE:-2}" "$name" "$(_pkgfile "$name")"; then
			echo "skip $name (done in an earlier run; AUTORESUME=0 builds it again)"
			continue
		fi
		echo "==> $name"
		# A package that owns a file below /bin, /lib or /sbin makes pacman
		# replace the link with a real directory.  Check again before each
		# build, not only once before the list: the next su then stops with
		# "env: '/bin/sh': No such file or directory".
		if ! _layout_links_ok; then
			echo "layout repair: /bin, /lib or /sbin is not a link"
			sh "$LFS_ROOT/layout.sh" || return 1
		fi
		_pam_su_fix || return 1
		_pam_system_password_fix || return 1
		_pam_passwd_fix || return 1
		if _keep_going; then
			_run_pkg "$name" "${_PKG_STAGE:-2}" || _fail_add "$name"
		else
			_run_pkg "$name" "${_PKG_STAGE:-2}"
		fi
	done < "$list"
}
