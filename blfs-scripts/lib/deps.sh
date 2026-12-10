#!/bin/sh
# deps.sh - the host tools this tree needs, for any distribution.
#
# This file holds two things only:
#
#   1. the tool list for blfs-scripts (HOST_DEPS) and for the ISO stage
#      (ISO_DEPS);
#   2. the path to scripts/host-deps.sh in the repository root, which does the
#      real work: find the package manager, work out what is missing, map a
#      tool to that manager's package name, and print or run the install
#      command.
#
# The mapping lives in that one shared file because lfs-scripts and apt-scripts
# need the same answers, and three copies drift apart.  The apt tree used to ask
# for dpkg-dev, which exists only on Debian and Ubuntu; Gentoo ships dpkg as
# app-arch/dpkg and has no dpkg-dev package at all.  Fixing a name like that is
# now one edit, in one place.
#
# This file is sourced, never executed:
#
#   blfs.sh and iso/mkiso.sh both get host_manager, missing_tools, map_tool,
#   install_cmd, deps_check and deps_report from the shared file.
#
# Supported managers: apt, dnf, yum, pacman, zypper, apk, xbps, emerge,
# slapt-get, eopkg, swupd, nix-env, brew.  An unknown manager still builds:
# run "blfs.sh host" and copy the printed command by hand.

HOST_DEPS="gcc make pkgconf m4 flex bison gawk texinfo gettext patch tar xz zstd \
curl wget rsync cpio bc perl python3 dialog xorriso squashfs-tools mtools \
dosfstools grub mountpoint"

# Tools that must exist for the ISO stage.
ISO_DEPS="xorriso mksquashfs grub-mkimage grub-mkrescue mtools mkfs.vfat dialog"

# Find scripts/host-deps.sh by walking up from the file that sourced us.  This
# file is sourced from blfs-scripts/lib (by blfs.sh) and from blfs-scripts/iso
# (by mkiso.sh), and a sourced file cannot trust $0, so try BASH_SOURCE, then
# $0, and look three directories up from each.
_deps_find_shared() {
	for _deps_start in "${BASH_SOURCE:-}" "$0"; do
		[ -n "$_deps_start" ] || continue
		_deps_dir=$(cd "$(dirname "$_deps_start")" 2>/dev/null && pwd) || continue
		_deps_up=0
		while [ "$_deps_up" -lt 4 ]; do
			if [ -f "$_deps_dir/scripts/host-deps.sh" ]; then
				printf '%s\n' "$_deps_dir/scripts/host-deps.sh"
				return 0
			fi
			_deps_dir=$(dirname "$_deps_dir")
			_deps_up=$((_deps_up + 1))
		done
	done
	return 1
}

HOST_DEPS_SH=$(_deps_find_shared)

if [ -z "$HOST_DEPS_SH" ]; then
	printf 'blfs-scripts: cannot find the shared host-tool file\n' >&2
	printf 'blfs-scripts: looked for scripts/host-deps.sh above %s\n' "${BASH_SOURCE:-$0}" >&2
	printf 'blfs-scripts: it ships in the repository root, next to blfs-scripts/\n' >&2
	# The callers ignore the return value sometimes; do not kill them.
	return 1 2>/dev/null || exit 1
fi

# shellcheck source=../scripts/host-deps.sh
. "$HOST_DEPS_SH"
