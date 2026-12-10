#!/bin/sh -e
# apt - the Debian package installer, built on dpkg.
#
# Hand-written: apt builds with cmake and its features must be chosen, not left
# to auto-detection, so the build is the same every time.
#
#   -DWITH_GNUTLS=OFF   the local repository is a file: URL, so the TLS method
#                       is not needed.  Turn it on after building GnuTLS.
#   -DWITH_DOC=OFF      no docbook, no po4a in the target
#   -DUSE_NLS=OFF       no translation catalogs
#   -DWITH_SYSTEMD=OFF  SysVinit only, as everywhere in this tree
#   -DBUILD_TESTING=OFF no test suite in the target
#
# apt must be built after dpkg: it links libapt-pkg against libdpkg.

pkgname=apt
pkgver=3.3.9
arch=amd64
section=admin
pkgdesc="Command-line package installer (apt) for StormFS"
url="https://deb.debian.org/debian/pool/main/a/apt/apt_3.3.9.tar.xz"
sha256=8fbdd4b548bbe036655661ba32ddb33387e510d11eb7b75846660489ecfe637e
depends="dpkg"
confs="-DWITH_GNUTLS=OFF -DWITH_DOC=OFF -DUSE_NLS=OFF -DWITH_SYSTEMD=OFF -DBUILD_TESTING=OFF -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var"
patches=""

. /sources/apt-build/deb.sh
deb_main
