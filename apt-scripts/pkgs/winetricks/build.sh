#!/bin/sh -e
# winetricks - install Windows redistributables into a Wine prefix.
#
# Hand-written only because there is no tarball: upstream publishes one shell
# script, and the package is that file.  Nothing is compiled.
#
# The script needs bash, wget, cabextract, unzip, which, coreutils, sed and gawk
# at run time.  None of those is a deb in this tree (bash, coreutils, sed and
# gawk come from the LFS base; cabextract and unzip are not built at all), so
# they are not in Depends: apt would refuse to install a package it cannot find.
# Install cabextract and unzip from BLFS or by hand.
#
# The upstream script has built-in help; the man page here is a short pointer.

pkgname=winetricks
pkgver=20260125
arch=all
section=misc
pkgdesc="Script to install Windows redistributables and work around problems in Wine"
url="https://raw.githubusercontent.com/Winetricks/winetricks/20260125/src/winetricks"
sha256=431f82fc74000e6c864409f1d8fb495d696c03928808e3e8acffc45179312a7b
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
# The file is served without a version in its name, so deb_fetch caches it as
# "winetricks".
src=$CACHE/winetricks
[ -f "$src" ] || deb_die "the winetricks script did not arrive in $CACHE"

# A script that runs is a script with a shebang and no syntax error.
head -n1 "$src" | grep -q '^#!' || deb_die "the download has no shebang"
sh -n "$src" || deb_die "the downloaded script has a syntax error"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/usr/bin"
install -m755 "$src" "$stage/usr/bin/winetricks"

install -d "$stage/usr/share/man/man1"
cat > "$stage/usr/share/man/man1/winetricks.1" <<'EOS'
.TH WINETRICKS 1 "2026-01-25" "winetricks" "User Commands"
.SH NAME
winetricks \- install Windows redistributables and work around Wine problems
.SH SYNOPSIS
.B winetricks
.I [verb ...]
.SH DESCRIPTION
Run with no arguments for the graphical list, or
.B winetricks list-all
for every verb.  See https://github.com/Winetricks/winetricks/wiki.
EOS

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
