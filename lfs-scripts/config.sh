#!/bin/sh
#
# config.sh - write the system files a fresh LFS base needs to boot.
#
# This is the `config` stage of bootstrap.sh.  It covers the files LFS chapter 9
# asks for by hand: /etc/inittab for the SysV init, the host name, /etc/hosts,
# /etc/shells and the network file the rc scripts read.
#
#   sudo sh config.sh                       hostname from /etc/hostname or this host
#   sudo sh config.sh --hostname laptop     set the host name
#   sudo sh config.sh --force               replace files that already exist
#   sh config.sh --dry-run                  print the plan, write nothing
#
# Existing files are kept unless --force is given, so a second run does not
# undo your edits.  The inittab is only written when /etc/rc.d/init.d/rc is in
# the target (the LFS bootscripts); without it the init would have nothing to
# start, and the file would be a trap.
#
# Environment: LFS (default /mnt/lfs).

set -u
umask 022

HERE=$(cd "$(dirname "$0")" && pwd)
LFS=${LFS:-/mnt/lfs}
export LFS
export LFS_SCRIPTS_DIR=$HERE
. "$HERE/lib/common.sh"

DRY=0
FORCE=0
HOSTNAME_ARG=

die() { echo "config.sh: $*" >&2; exit 1; }
say() { printf '%s\n' "-> $*"; }

run() {
	if [ "$DRY" = 1 ]; then
		printf '   [dry-run] %s\n' "$*"
		return 0
	fi
	printf '   %s\n' "$*"
	"$@"
}

usage() {
	cat <<EOF
usage: $0 [--hostname NAME] [--force] [--dry-run]

  --hostname NAME  host name to write (default: /etc/hostname, then this host)
  --force          replace files that already exist
  --dry-run        print the plan and write nothing

Environment: LFS (default $LFS).
EOF
}

while [ $# -gt 0 ]; do
	case $1 in
		--hostname) HOSTNAME_ARG=$2; shift 2 ;;
		--force) FORCE=1; shift ;;
		--dry-run) DRY=1; shift ;;
		--target) LFS=$2; export LFS; shift 2 ;;
		-h|--help) usage; exit 0 ;;
		*) usage; die "unknown argument: $1" ;;
	esac
done

# --------------------------------------------------------------- checks -----
if [ "$DRY" != 1 ]; then
	[ "$(id -u)" = 0 ] || die "writing the system files must run as root"
fi
[ -d "$LFS/etc" ] || die "$LFS is not a built system (no /etc); run the base stage first"

# _put <path> <mode> <content-file> - install unless it exists (or --force)
_put() {
	_path=$1
	_mode=$2
	_src=$3
	if [ -e "$_path" ] && [ "$FORCE" != 1 ]; then
		say "keep $_path (use --force to replace)"
		rm -f "$_src"
		return 0
	fi
	if [ "$DRY" = 1 ]; then
		say "would write $_path:"
		sed 's/^/   /' "$_src"
		rm -f "$_src"
		return 0
	fi
	run install -m "$_mode" "$_src" "$_path"
	rm -f "$_src"
}

_tmp() { mktemp "${TMPDIR:-/tmp}/lfs-config.XXXXXX" || die "mktemp failed"; }

say "target: $LFS"

# --------------------------------------------------------------- hostname ---
HOSTNAME_VALUE=$HOSTNAME_ARG
if [ -z "$HOSTNAME_VALUE" ] && [ -f "$LFS/etc/hostname" ]; then
	HOSTNAME_VALUE=$(tr -d '\n' < "$LFS/etc/hostname")
fi
if [ -z "$HOSTNAME_VALUE" ]; then
	HOSTNAME_VALUE=$(hostname 2>/dev/null || echo lfs)
fi
HOSTNAME_VALUE=$(printf '%s' "$HOSTNAME_VALUE" | tr -cd 'A-Za-z0-9.-')
[ -n "$HOSTNAME_VALUE" ] || HOSTNAME_VALUE=lfs
say "host name: $HOSTNAME_VALUE"

_t=$(_tmp); printf '%s\n' "$HOSTNAME_VALUE" > "$_t"
_put "$LFS/etc/hostname" 0644 "$_t"

# ---------------------------------------------------------------- inittab ---
if [ ! -x "$LFS/etc/rc.d/init.d/rc" ] && [ ! -f "$LFS/etc/rc.d/init.d/rc" ]; then
	say "no /etc/rc.d/init.d/rc in the target; skipping /etc/inittab"
	say "  (build the lfs-bootscripts package, then run this stage again)"
else
	_t=$(_tmp)
	cat > "$_t" <<'EOF'
# /etc/inittab - written by lfs-scripts/config.sh
#
# The SysV init runs the LFS rc script once per runlevel.  Runlevel 3 is the
# default: full multiuser with the network.  The six agetty lines give the
# virtual consoles.

id:3:initdefault:

si::sysinit:/etc/rc.d/init.d/rc S

l0:0:wait:/etc/rc.d/init.d/rc 0
l1:S1:wait:/etc/rc.d/init.d/rc 1
l2:2:wait:/etc/rc.d/init.d/rc 2
l3:3:wait:/etc/rc.d/init.d/rc 3
l4:4:wait:/etc/rc.d/init.d/rc 4
l5:5:wait:/etc/rc.d/init.d/rc 5
l6:6:wait:/etc/rc.d/init.d/rc 6

ca:12345:ctrlaltdel:/sbin/shutdown -t1 -a -r now

su:S016:once:/sbin/sulogin

1:2345:respawn:/sbin/agetty --noclear tty1 9600
2:2345:respawn:/sbin/agetty tty2 9600
3:2345:respawn:/sbin/agetty tty3 9600
4:2345:respawn:/sbin/agetty tty4 9600
5:2345:respawn:/sbin/agetty tty5 9600
6:2345:respawn:/sbin/agetty tty6 9600
EOF
	_put "$LFS/etc/inittab" 0644 "$_t"
fi

# ------------------------------------------------------------------ hosts ---
_t=$(_tmp)
cat > "$_t" <<EOF
# /etc/hosts - written by lfs-scripts/config.sh
127.0.0.1   localhost
127.0.1.1   $HOSTNAME_VALUE
::1         localhost ip6-localhost ip6-loopback
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters
EOF
_put "$LFS/etc/hosts" 0644 "$_t"

# ---------------------------------------------------------------- shells ----
_t=$(_tmp)
cat > "$_t" <<'EOF'
# /etc/shells - written by lfs-scripts/config.sh
/bin/sh
/bin/bash
EOF
_put "$LFS/etc/shells" 0644 "$_t"

# --------------------------------------------------------------- network ----
if [ -d "$LFS/etc/sysconfig" ]; then
	_t=$(_tmp)
	cat > "$_t" <<EOF
# /etc/sysconfig/network - written by lfs-scripts/config.sh
# The rc scripts read HOSTNAME from here at boot.
HOSTNAME=$HOSTNAME_VALUE
EOF
	_put "$LFS/etc/sysconfig/network" 0644 "$_t"
else
	say "no /etc/sysconfig in the target; skipping the network file"
fi

# -------------------------------------------------------------- resolv.conf -
if [ ! -e "$LFS/etc/resolv.conf" ] && [ -f /etc/resolv.conf ]; then
	if [ "$DRY" = 1 ]; then
		say "would copy this host's /etc/resolv.conf into the target"
	else
		run install -m 0644 /etc/resolv.conf "$LFS/etc/resolv.conf"
		say "copied /etc/resolv.conf (nameservers for the first boot)"
	fi
fi

say "system files done"
exit 0
