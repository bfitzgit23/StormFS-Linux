#!/bin/sh -e
# go-bin - the Go toolchain from the official prebuilt tarball.
#
# Hand-written, because there is nothing to compile: the SLFS go page builds Go
# from source and needs a working Go of the previous release as the bootstrap
# compiler, so this tree installs the release tarball instead.  A generated port
# would look for a build system the tarball does not have.
#
# The layout matches the pacman PKGBUILD: /usr/lib/go is GOROOT, /usr/bin/go and
# /usr/bin/gofmt are symlinks into it, and /etc/profile.d/go.sh puts the binary
# directory in PATH for login shells.
#
# glibc is a base package from lfs-scripts, not a .deb, so it is not in Depends.
# Version and checksum come from https://go.dev/dl/?mode=json; bump both
# together.  Nothing here was run on a target: this host has no dpkg and no LFS.

pkgname=go-bin
pkgver=1.27.5
arch=amd64
section=devel
pkgdesc="Go programming language compiler and tools (official tarball)"
url="https://go.dev/dl/go1.27.5.linux-amd64.tar.gz"
sha256=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/usr/lib/go" "$stage/usr/bin" "$stage/etc/profile.d"

# The tarball unpacks to go/, and deb_unpack returns that directory.
cp -a "$_src/." "$stage/usr/lib/go/"
[ -x "$stage/usr/lib/go/bin/go" ] || deb_die "the Go tarball has no bin/go"

ln -s /usr/lib/go/bin/go "$stage/usr/bin/go"
ln -s /usr/lib/go/bin/gofmt "$stage/usr/bin/gofmt"

cat > "$stage/etc/profile.d/go.sh" <<'EOS'
# Go: the toolchain lives in /usr/lib/go, the binary directory is not in PATH.
export GOROOT=/usr/lib/go
case ":$PATH:" in
	*:/usr/lib/go/bin:*) ;;
	*) export PATH="$PATH:/usr/lib/go/bin" ;;
esac
EOS
chmod 0644 "$stage/etc/profile.d/go.sh"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
