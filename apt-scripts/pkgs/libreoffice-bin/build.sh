#!/bin/sh -e
# libreoffice-bin - LibreOffice from the official Document Foundation bundle.
#
# Hand-written, because the bundle is a tarball of .deb files and there is
# nothing to compile.  BLFS builds LibreOffice from source in several hours;
# this recipe unpacks the official build instead.
#
# Each .deb inside the bundle is an ar archive that holds data.tar.{xz,zst,gz}.
# `dpkg-deb -x` unpacks that member into the staging tree, so the upstream
# layout (/usr/lib/libreoffice, /usr/share/libreoffice, /usr/bin/soffice) is
# kept: no /opt relocation and no wrapper script.
#
# Only the desktop components are installed.  Base, Math and Draw are included
# because the Writer and Calc menus expect them; the language packs and help
# packs are separate packages and stay out.
#
# LibreOffice links libxslt and libxml2.  libxml2 is in the LFS base, libxslt
# is not, and no table here builds it: add it from BLFS chapter 9 before the
# suite is expected to run.

pkgname=libreoffice-bin
pkgver=26.8.3
arch=amd64
section=editors
pkgdesc="LibreOffice office suite (official Document Foundation binary build)"
url="https://download.documentfoundation.org/libreoffice/stable/26.8.3/deb/x86_64/LibreOffice_26.8.3_Linux_x86-64_deb.tar.gz"
sha256=e7cd3538e85818ff9dd9bb65386769fde927011242aace5a144989f4000dcabf
depends="gtk3 glib cairo pango gdk-pixbuf harfbuzz freetype fontconfig libpng expat dbus libX11 libXext libXrender libXrandr libXinerama libXfixes libXcursor libSM libICE libXt libXi"
confs=""
patches=""

_components="core common ure writer calc impress draw math base base-core"

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
[ -d "$_src/DEBS" ] ||
	deb_die "no DEBS directory in $_src: the bundle layout changed"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

_missing=""
for comp in $_components; do
	deb=$(ls "$_src"/DEBS/libreoffice-"$comp"_*.deb 2>/dev/null | head -n1)
	# a few components are not prefixed with "libreoffice-"
	[ -n "$deb" ] ||
		deb=$(ls "$_src"/DEBS/"$comp"_*.deb 2>/dev/null | head -n1)
	if [ -z "$deb" ]; then
		deb_msg "warning: component '$comp' is not in this bundle"
		_missing="$_missing $comp"
		continue
	fi
	deb_msg "unpack $(basename "$deb")"
	dpkg-deb -x "$deb" "$stage" ||
		deb_die "dpkg-deb -x failed on $(basename "$deb")"
done

# Writer, Calc and Impress are the point of the package: an empty staging tree
# means the component names changed upstream.
[ -x "$stage/usr/lib/libreoffice/program/soffice.bin" ] ||
	deb_die "soffice.bin is missing; the component names in this bundle differ"

# upstream menu entries and icons come from libreoffice-common
chmod 0755 "$stage/usr/lib/libreoffice/program/soffice.bin"
[ -z "$_missing" ] ||
	deb_msg "packed without:$_missing (the rest of the suite still works)"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
