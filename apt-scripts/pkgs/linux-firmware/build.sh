#!/bin/sh -e
# linux-firmware - the firmware blobs for the Linux kernel.
#
# Hand-written, because there is nothing to compile: the release is a tree of
# finished blobs.  The recipe copies it into the staging tree unchanged and
# packs that.
#
# The kernel loads these from /usr/lib/firmware at boot and on device probe.
# Without them a laptop has no Wi-Fi and a Radeon card has no working modeset,
# even when the driver is built in.  The paths must stay exactly as upstream
# ships them, because they must match the names in MODULE_FIRMWARE() and the
# versioned symlinks several drivers ask for; do not move files inside
# /usr/lib/firmware.
#
# Upstream publishes no checksum file, only a detached GPG signature.  The hash
# below is the one in ../blfs-scripts/pkgs/linux-firmware, so re-check it after
# every version bump.
#
# Nothing is a deb dependency: the kernel and kmod are base packages, not
# packages this tree builds.  Size is about 1.5 GiB installed, so allow space
# in the repository as well as in the target.

pkgname=linux-firmware
pkgver=20261124
arch=amd64
section=admin
pkgdesc="Firmware files for Linux device drivers (Wi-Fi, Bluetooth, GPU, audio)"
url="https://cdn.kernel.org/pub/linux/kernel/firmware/linux-firmware-20261124.tar.xz"
sha256=2cabe10253005f55bf4bbc0ebb25c0964d66f7c4121ffa47853ff1e70ea1aa54
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

# The whole tree, paths unchanged.  Symlinks are part of the interface: several
# drivers ask for a versioned name that points at the newest blob.
install -d "$stage/usr/lib/firmware"
cp -a "$_src/." "$stage/usr/lib/firmware/"

# Upstream licence and the file that says which firmware belongs to which
# driver.  Keep them out of /usr/lib/firmware so they cannot be mistaken for a
# blob.
install -d "$stage/usr/share/licenses/$pkgname"
for f in LICEN[CS]E* WHENCE README.md; do
	[ -e "$stage/usr/lib/firmware/$f" ] || continue
	mv "$stage/usr/lib/firmware/$f" "$stage/usr/share/licenses/$pkgname/"
done

# Drop the build helpers; they are for people regenerating the tree.
rm -rf "$stage/usr/lib/firmware/.git" \
       "$stage/usr/lib/firmware/copy-firmware.sh" \
       "$stage"/usr/lib/firmware/filter-*.sh \
       "$stage/usr/lib/firmware/dedup-firmware.sh" \
       "$stage/usr/lib/firmware/Makefile"

# A package that copies nothing would still be called "installed".
[ -d "$stage/usr/lib/firmware" ] && [ -n "$(ls -A "$stage/usr/lib/firmware")" ] ||
	deb_die "the tarball holds no firmware files"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
