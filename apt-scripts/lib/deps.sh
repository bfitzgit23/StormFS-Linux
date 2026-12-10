#!/bin/sh
# deps.sh - host tools for the dpkg/apt tree.
#
# The list of tools belongs to this tree; the package-name mapping does not.
# Every tree (lfs-scripts, blfs-scripts, apt-scripts) sources the one table in
# ../../scripts/host-deps.sh, so a fix for one host distribution reaches all
# three.  Do not add a second mapping here.
#
# The host needs no Debian tools at all.  `dpkg-scanpackages` runs inside the
# target (lib/deb.sh, deb_index), and the package manager itself is built from
# source there, so neither dpkg, nor dpkg-dev, nor fakeroot is required on the
# build machine.  dpkg-dev exists only on Debian and Ubuntu: Gentoo has no such
# package, and asking for it there stops the run before it starts.  dpkg-deb
# and fakeroot are useful on the host only to look inside a finished .deb, so
# they are optional and are not in HOST_DEPS.
#
# POSIX sh, no bash-only syntax.

HOST_DEPS="gcc g++ make pkgconf m4 flex bison gawk texinfo gettext patch tar \
xz zstd curl wget rsync cpio bc perl python3 dialog xorriso squashfs-tools \
mtools dosfstools grub mountpoint"

# Tools that must exist for the ISO stage.
ISO_DEPS="xorriso mksquashfs grub-mkimage grub-mkrescue mtools mkfs.vfat dialog"

# ------------------------------------------------------------------ table ----
# Resolve the shared table from this file's own place, not from $PWD.  apt.sh
# exports APT_SCRIPTS_DIR before it sources lib/, so that is the first check;
# the other two cover a direct "sh -c '. lib/deps.sh'" and bash's BASH_SOURCE.
if [ -n "${APT_ROOT:-}" ] && [ -f "$APT_ROOT/../scripts/host-deps.sh" ]; then
	. "$APT_ROOT/../scripts/host-deps.sh"
elif [ -n "${BASH_SOURCE:-}" ] &&
	[ -f "$(dirname "$BASH_SOURCE")/../../scripts/host-deps.sh" ]; then
	. "$(dirname "$BASH_SOURCE")/../../scripts/host-deps.sh"
elif [ -f "$(dirname "$0")/../../scripts/host-deps.sh" ]; then
	. "$(dirname "$0")/../../scripts/host-deps.sh"
elif [ -f "$PWD/scripts/host-deps.sh" ]; then
	. "$PWD/scripts/host-deps.sh"
else
	printf 'apt-scripts: cannot find scripts/host-deps.sh (the host tool table)\n' >&2
	printf 'apt-scripts: run apt.sh from the repository, or set APT_SCRIPTS_DIR\n' >&2
	return 1 2>/dev/null || exit 1
fi
