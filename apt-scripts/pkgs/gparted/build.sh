#!/bin/sh -e
# gparted - the GTK partition editor.
#
# Hand-written, because its configure step needs switches that a generated port
# cannot know: the help manual wants gnome-doc-utils and yelp-tools, which
# nothing else on this system uses, and a normal user must be able to start it
# from a menu entry and let it take display access (--enable-xhost-root).
#
# Source: the Debian mirror carries the upstream release tarball
# (gparted_1.8.0.orig.tar.gz).  The SourceForge download for 1.8.1 answers
# 403/404 to direct requests, and the GitHub tag archive has no generated
# ./configure, so the release tarball from the mirror is used.  1.8.0 is the
# newest release tarball that could be downloaded and hashed.
#
# Build dependencies that no table in this tree lists, so install them from
# BLFS by hand first: the C++ binding stack gtkmm3, glibmm, atkmm, pangomm,
# cairomm and libsigc++ (BLFS ch. 25), plus parted (ch. 5), udisks2 (ch. 5),
# polkit (ch. 4) and librsvg (ch. 10).  Configure names the first one that is
# missing.
#
# Run-time helpers are optional: the filesystem tools (e2fsprogs, dosfstools,
# ntfs-3g, xfsprogs, btrfs-progs, exfatprogs) come from BLFS.  Without them
# gparted still opens and shows the partitions; it cannot act on that type.

pkgname=gparted
pkgver=1.8.0
arch=amd64
section=admin
pkgdesc="Graphical partition editor for creating, reorganizing and deleting disk partitions"
url="https://deb.debian.org/debian/pool/main/g/gparted/gparted_1.8.0.orig.tar.gz"
sha256=f584ed4be7fd09c2cf6a784778a8540970d985f0ac8e5a7bd0628528a3ab5609
depends="gtk3"
confs="--disable-doc --enable-xhost-root"
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_patches "$_src"
deb_build "$_src"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
deb_install "$_src" "$stage"

[ -x "$stage/usr/sbin/gparted" ] ||
	deb_die "the build installed no /usr/sbin/gparted"

# The menu entry calls gparted directly; make the polkit action usable.
if [ -d "$stage/usr/share/polkit-1/actions" ]; then
	chmod 644 "$stage"/usr/share/polkit-1/actions/*.policy
fi

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
