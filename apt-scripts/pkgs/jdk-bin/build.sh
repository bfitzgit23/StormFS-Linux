#!/bin/sh -e
# jdk-bin - a Java Development Kit from a prebuilt image.
#
# Hand-written, because a JVM cannot be built from source without an earlier
# JDK, and the SLFS book starts from a binary JDK too.  This recipe installs
# Eclipse Temurin 17 (OpenJDK, GPLv2 with the Classpath exception) for x86_64
# into /opt, the way the book does, and leaves a stable /opt/jdk link for
# PrismLauncher and any later source build.
#
# Version and checksum come from the Adoptium API:
#   https://api.adoptium.net/v3/assets/latest/17/hotspot?os=linux&architecture=x64&image_type=jdk
# Bump pkgver and sha256 together when 17 moves to a new build.
#
# The tarball unpacks into jdk-<version>+<build>; the "+build" part is not in
# pkgver, so the recipe takes the directory deb_unpack returns.
#
# glibc is a base package from lfs-scripts, not a .deb, so it is not in Depends.
# alsa-lib, cups, giflib, libX11 and fontconfig are optional: without them Java
# has no sound, no printing and no graphical windows.

pkgname=jdk-bin
pkgver=17.0.21.1
arch=amd64
section=devel
pkgdesc="Java Development Kit 17 (Eclipse Temurin, prebuilt)"
url="https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_linux_hotspot_17.0.21.1_2.tar.gz"
sha256=0b0ac5eab6db6abaec68c9913bcddb31321e5da411c45073d520d9c125e6f7b4
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/opt/openjdk-17-bin" "$stage/etc/profile.d"

cp -a "$_src/." "$stage/opt/openjdk-17-bin/"
[ -x "$stage/opt/openjdk-17-bin/bin/java" ] || deb_die "the JDK tarball has no bin/java"

ln -s openjdk-17-bin "$stage/opt/jdk"

cat > "$stage/etc/profile.d/jdk.sh" <<'EOS'
# Java: /opt/jdk points at the installed JDK.
export JAVA_HOME=${JAVA_HOME:-/opt/jdk}
case ":$PATH:" in
	*:/opt/jdk/bin:*) ;;
	*) export PATH="$PATH:/opt/jdk/bin" ;;
esac
EOS
chmod 0644 "$stage/etc/profile.d/jdk.sh"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
