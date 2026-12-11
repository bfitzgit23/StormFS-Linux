#!/bin/sh
# deps.sh - host tools for the LFS base build.
#
# This is the `host` stage of bootstrap.sh, and the same step the apt and BLFS
# trees have: it finds the host's package manager, lists what the base build
# needs and prints the exact install command.  `bootstrap.sh host --install`
# runs that command; without --install nothing is installed.
#
# The names that differ between distributions live in ../scripts/host-deps.sh,
# one map per package manager, so this file only says WHICH tools the base
# uses.  Gentoo is covered there: it has no dpkg-dev package at all (dpkg is
# app-arch/dpkg), and every tool is mapped to a category/package atom.
#
# The list below comes from what bootstrap.sh and steps/ actually call:
#
#   gcc, make          the whole toolchain, chapters 5 to 8
#   pkgconf            steps/chapter06/pkgconf.sh
#   m4, bison, flex    steps/chapter06 (m4, bison), chapter07 (flex)
#   gawk               steps/chapter06/gawk.sh and the configure scripts
#   gettext            msgfmt in the gettext and gcc steps
#   patch              steps/chapter08/*.sh
#   tar, xz, bzip2,    _unpack and _download in lib/common.sh, and every
#   gzip, zstd         source tarball in steps/
#   curl, wget         _download in lib/common.sh
#   rsync              steps/chapter07 for the toolchain copy
#   perl, python3      steps/chapter05 to chapter08
#   sed, grep, file    steps/ and the configure scripts
#   mountpoint         _mountfs and _umountfs in lib/common.sh
#
# Not listed, because every host has them or because a name check would lie:
#
#   texinfo    its command is makeinfo, not texinfo, so a check for "texinfo"
#              would report it missing on a host that has it.  makeinfo is
#              needed by the libstdc++ step.  When a step stops with
#              "makeinfo: not found", install texinfo:
#                  apt install texinfo   dnf install texinfo
#                  pacman -S texinfo     emerge sys-apps/texinfo
#   coreutils, findutils, diffutils, util-linux, bash
#              part of every host install; the checks above already use
#              their commands (sed, grep, file, mountpoint)
#
# The ISO stage needs the tools that blfs-scripts/iso/mkiso.sh checks for
# itself (line "need="): xorriso, mksquashfs, mkfs.vfat, mcopy/mmd and
# grub-mkimage.

HERE=$(cd "$(dirname "$0")" && pwd)
SHARED=$HERE/../scripts/host-deps.sh
if [ ! -f "$SHARED" ]; then
	echo "deps.sh: $SHARED is missing; run this from a full checkout" >&2
	exit 1
fi

HOST_DEPS="gcc make pkgconf m4 flex bison gawk gettext patch tar xz zstd \
bzip2 gzip curl wget rsync perl python3 sed grep file mountpoint \
parted sgdisk mkfs.ext4 mkfs.vfat wipefs lsblk"

ISO_DEPS="xorriso mksquashfs mkfs.vfat mcopy mmd grub-mkimage"

export HOST_DEPS ISO_DEPS

. "$SHARED"

# ---------------------------------------------------------------- direct ----
# Sourced by bootstrap.sh (where $0 is bootstrap.sh), this block does nothing.
# Run as "sh lfs-scripts/deps.sh", it reports, or installs with --install.
if [ "${0##*/}" = deps.sh ]; then
	case ${1:-} in
		'')        deps_report; deps_check ;;
		report)    deps_report ;;
		install|--install|-i) deps_check --install ;;
		iso)       deps_check --iso ;;
		*)         deps_check "$@" ;;
	esac
fi
