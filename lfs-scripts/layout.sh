#!/bin/sh
#
# layout.sh - create the LFS base directory layout at $LFS.
#
# This is LFS chapter 7, "Creating the Directories", done on the host instead
# of inside the chroot.  A freshly formatted partition is empty, so apt.sh and
# blfs.sh cannot install anything into it: they run through a chroot and need
# /usr, /etc, /var and the link targets to exist first.  Both drivers call this
# script from need_target, so one command on a clean mount is enough.
#
#   sudo sh layout.sh                     create the layout at $LFS
#   sudo sh layout.sh --target /mnt/lfs   another target
#   sh layout.sh --dry-run                print the commands, touch nothing
#   sh layout.sh --check                  exit 1 when something is missing
#
# It is idempotent: run it again and the existing directories stay as they are,
# only the missing ones and the modes are set again.  Root is needed for the
# owner and the modes (/root 0750, /tmp and /var/tmp 1777).
#
# Environment: LFS (default /mnt/lfs).

set -u
umask 022

LFS=${LFS:-/mnt/lfs}
DRY=0
CHECK=0
PERM_FAIL=0

die() { echo "layout.sh: $*" >&2; exit 1; }
say() { printf '%s\n' "-> $*"; }

usage() {
	cat <<EOF
usage: $0 [--target DIR] [--dry-run] [--check]

  --target DIR  create the layout in DIR (default \$LFS, $LFS)
  --dry-run     print the commands and touch nothing
  --check       report what is missing; touch nothing; exit 1 on a gap

The target layout is the FHS tree of LFS chapter 7: /usr, /etc, /var, /boot,
/home, /opt, /srv, /media, /proc, /sys, /dev, /run, /tmp (1777), /root (0750),
/usr/local, the man and info trees, and /var/run -> /run.
EOF
}

while [ $# -gt 0 ]; do
	case $1 in
		--target)   shift; [ $# -gt 0 ] || die "--target needs a directory"; LFS=$1 ;;
		--target=*) LFS=${1#--target=} ;;
		--dry-run)  DRY=1 ;;
		--check)    CHECK=1 ;;
		-h|--help)  usage; exit 0 ;;
		*)          usage >&2; exit 1 ;;
	esac
	shift
done

# Absolute target, no trailing slash.
case $LFS in
	/*) ;;
	*)  LFS=$(pwd)/$LFS ;;
esac
while [ "$LFS" != / ] && [ "${LFS%/}" != "$LFS" ]; do
	LFS=${LFS%/}
done
[ -n "$LFS" ] || die "the target is empty (LFS=)"

# A system path would rewrite the host, so refuse it before anything else.
case $LFS in
	/|/bin|/boot|/dev|/etc|/home|/lib|/lib64|/mnt|/opt|/proc|/root|/run|\
	/sbin|/srv|/sys|/tmp|/usr|/var|/usr/*|/etc/*|/var/*|/home/*|/root/*)
		die "refusing to use $LFS: that is part of the running system" ;;
esac

is_root() { [ "$(id -u)" = 0 ]; }

_ROOT_NEEDED="the layout needs root (sudo sh layout.sh)"

# _mkdir <relative path> - print the command, run it unless --dry-run
_mkdir() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] mkdir -p %s\n' "$LFS/$1"
		return 0
	fi
	printf '   mkdir -p %s\n' "$LFS/$1"
	mkdir -p "$LFS/$1" || die "cannot create $LFS/$1"
}

# _mode <mode> <relative path> - set one mode, keep going when it fails
_mode() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] chmod %s %s\n' "$1" "$LFS/$2"
		return 0
	fi
	printf '   chmod %s %s\n' "$1" "$LFS/$2"
	if ! chmod "$1" "$LFS/$2" 2>/dev/null; then
		printf 'layout.sh: warn: cannot set mode %s on %s (filesystem refuses it)\n' \
			"$1" "$LFS/$2" >&2
		PERM_FAIL=1
	fi
}

# _owner <owner:group> <relative path> - chown one path, keep going when it fails
_owner() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] chown %s %s\n' "$1" "$LFS/$2"
		return 0
	fi
	printf '   chown %s %s\n' "$1" "$LFS/$2"
	if ! chown "$1" "$LFS/$2" 2>/dev/null; then
		printf 'layout.sh: warn: cannot set the owner of %s (filesystem refuses it)\n' \
			"$LFS/$2" >&2
		PERM_FAIL=1
	fi
}

_link() { # _link <target> <link, relative to $LFS>
	if [ "$DRY" = 1 ]; then
		[ -d "$LFS/$2" ] && [ ! -L "$LFS/$2" ] &&
			printf '   [dry-run] repair: move what %s holds into %s, then make the link\n' \
				"$LFS/$2" "$LFS/$1"
		printf '   [dry-run] ln -sfn %s %s\n' "$1" "$LFS/$2"
		return 0
	fi
	# Repair: an old target may still have a real directory where the book has
	# a link.  That is what stops the build: a /lib directory leaves
	# /lib64/ld-linux-x86-64.so.2 -> ../lib/ld-linux-x86-64.so.2 pointing at
	# nothing, so every chroot command fails with "No such file or directory".
	# Move what the directory holds into the link target, drop the empty
	# leftovers, and make the link.  Nothing is deleted: an entry that the
	# target already has is dropped only when it is an empty directory.
	if [ -d "$LFS/$2" ] && [ ! -L "$LFS/$2" ]; then
		printf '   repair: %s is a directory, not a link\n' "$LFS/$2"
		mkdir -p "$LFS/$1" || die "cannot create the directory $LFS/$1"
		for _e in "$LFS/$2"/* "$LFS/$2"/.[!.]* "$LFS/$2"/..?*; do
			{ [ -e "$_e" ] || [ -L "$_e" ]; } || continue
			_t=$LFS/$1/${_e##*/}
			if [ -e "$_t" ] || [ -L "$_t" ]; then
				if [ -d "$_e" ] && [ ! -L "$_e" ] && rmdir "$_e" 2>/dev/null; then
					printf '   repair: dropped the empty %s (%s has its own)\n' \
						"$_e" "$LFS/$1"
				else
					printf '   repair: kept %s (%s already exists)\n' "$_e" "$_t"
				fi
				continue
			fi
			printf '   repair: mv %s %s/\n' "$_e" "$LFS/$1"
			mv -n "$_e" "$LFS/$1/" || die "cannot move $_e"
		done
		rmdir "$LFS/$2" ||
			die "$LFS/$2 holds files that clash with $LFS/$1; move them away first"
		printf '   repair: %s is gone, it becomes a link\n' "$LFS/$2"
	fi
	printf '   ln -sfn %s %s\n' "$1" "$LFS/$2"
	ln -sfn "$1" "$LFS/$2" || die "cannot link $1 to $LFS/$2"
}

# The whole tree, one path per line: the book's mkdir lines plus the top-level
# directories the chroot itself needs on an empty partition.  /root, /tmp and
# /var/tmp are not here: they have their own mode below.
_tree() {
	cat <<'EOF'
boot
dev
dev/pts
dev/shm
etc
etc/opt
etc/sysconfig
home
lib64
media
media/floppy
media/cdrom
mnt
opt
proc
run
run/lock
srv
sys
usr
usr/bin
usr/sbin
usr/lib
usr/lib64
usr/lib/firmware
usr/lib/locale
usr/include
usr/src
usr/local
usr/local/bin
usr/local/lib
usr/local/sbin
usr/local/include
usr/local/src
usr/share
usr/share/color
usr/share/dict
usr/share/doc
usr/share/info
usr/share/locale
usr/share/man
usr/share/misc
usr/share/terminfo
usr/share/zoneinfo
usr/local/share
usr/local/share/color
usr/local/share/dict
usr/local/share/doc
usr/local/share/info
usr/local/share/locale
usr/local/share/man
usr/local/share/misc
usr/local/share/terminfo
usr/local/share/zoneinfo
var
var/cache
var/lib
var/lib/color
var/lib/locate
var/lib/misc
var/local
var/log
var/mail
var/opt
var/spool
EOF
	for n in 1 2 3 4 5 6 7 8; do
		printf 'usr/share/man/man%s\n' "$n"
		printf 'usr/local/share/man/man%s\n' "$n"
	done
}

create_layout() {
	# --dry-run only prints, so it works as any user.
	[ "$DRY" = 1 ] || is_root || die "$_ROOT_NEEDED"
	say "target layout in $LFS"
	_mkdir ""
	# A pipe would run the loop in a subshell, where die cannot stop the
	# script, so take the list into a variable first.
	dirs=$( _tree )
	for d in $dirs; do
		_mkdir "$d"
	done
	# The three directories with a mode of their own sit outside the list, so
	# a first run creates them with that mode and a later run only repeats it.
	_mkdir root
	_mkdir tmp
	_mkdir var/tmp
	_mode 0750 root
	_mode 1777 tmp
	_mode 1777 var/tmp
	_link /run var/run
	_link /run/lock var/lock
	# LFS 12 has a merged /usr: /bin, /lib and /sbin are links to usr/,
	# not directories.  /lib must be the link: the glibc step writes
	# lib64/ld-linux-x86-64.so.2 -> ../lib/ld-linux-x86-64.so.2, and that
	# resolves to usr/lib.  With a real /lib the loader is unreachable and
	# every chroot command fails with "failed to run /usr/bin/env: No such
	# file or directory".
	_link usr/bin bin
	_link usr/lib lib
	_link usr/sbin sbin
	# The book changes ownership to root:root before the chroot starts.
	_owner root:root ""
	_mode 0755 ""
	if [ "$PERM_FAIL" = 1 ]; then
		printf 'layout.sh: the tree is complete, but the modes or the owner above were refused\n' >&2
		printf 'layout.sh: fix them before the build (/root 0750, /tmp and /var/tmp 1777, root:root)\n' >&2
		return 1
	fi
	say "layout ready: $LFS"
}

check_layout() {
	missing=0
	dirs=$( _tree )
	for d in $dirs; do
		[ -d "$LFS/$d" ] || { printf 'missing: %s/%s\n' "$LFS" "$d"; missing=1; }
	done
	for l in var/run var/lock bin lib sbin; do
		[ -L "$LFS/$l" ] || { printf 'missing link: %s/%s\n' "$LFS" "$l"; missing=1; }
	done
	if command -v stat >/dev/null 2>&1; then
		[ "$(stat -c %a "$LFS/root" 2>/dev/null)" = 750 ] ||
			{ printf 'wrong mode: %s/root (want 750)\n' "$LFS"; missing=1; }
		for d in tmp var/tmp; do
			[ "$(stat -c %a "$LFS/$d" 2>/dev/null)" = 1777 ] ||
				{ printf 'wrong mode: %s/%s (want 1777)\n' "$LFS" "$d"; missing=1; }
		done
	fi
	[ "$missing" = 0 ] || return 1
	say "layout complete: $LFS"
}

if [ "$CHECK" = 1 ]; then
	check_layout
	exit $?
fi

create_layout
