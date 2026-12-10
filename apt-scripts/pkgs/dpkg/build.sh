#!/bin/sh -e
# dpkg - the Debian package manager itself.
#
# Hand-written, because this package is what the rest of the tree installs
# with: it cannot come from a generated port, and it needs features turned off
# that the LFS base already provides.
#
#   --disable-start-stop-daemon  SysVinit from the base ships its own binary
#   --without-selinux            the base has no libselinux
#   --disable-dselect            command removed upstream; do not build the
#                                compatibility wrapper
#
# dpkg is installed with dpkg-deb, not with apt: nothing else exists yet.

pkgname=dpkg
pkgver=1.23.12
arch=amd64
section=admin
pkgdesc="Debian package manager for StormFS (dpkg)"
url="https://deb.debian.org/debian/pool/main/d/dpkg/dpkg_1.23.12.tar.xz"
sha256=829e7a454f61232b33372c1564b803ab16cfc98e08bd2ec1e2b94bdb1fb97502
depends=""
confs="--disable-dselect --disable-start-stop-daemon --without-selinux --without-libselinux"
patches=""

. /sources/apt-build/deb.sh
deb_main
