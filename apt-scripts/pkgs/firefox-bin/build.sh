#!/bin/sh -e
# firefox-bin - Mozilla Firefox from Mozilla's binary tarball.
#
# Hand-written, because there is nothing to compile: Mozilla ships a complete,
# self-contained tree.  The browser needs its own directory, so it goes to
# /opt/firefox and the launchers in /usr/bin are symlinks into it.
#
# BLFS builds Firefox from source (about 45 minutes and 5 GB of RAM).  This
# recipe installs the official Mozilla build instead, which is what the ISO
# uses: it carries the Mozilla signature and the bundled fonts.
#
# The checksum is a SHA-512 because that is what Mozilla publishes; the helper
# downloads with SKIP and the hash is checked here, after the download.
#
# Firefox links NSS and NSPR, and neither the LFS base nor any table in this
# tree builds them.  Build them from BLFS chapter 17 before the browser is
# expected to start; the package installs without them and fails at launch.

pkgname=firefox-bin
pkgver=162.0
arch=amd64
section=net
pkgdesc="Mozilla Firefox web browser (official Mozilla binary build)"
url="https://ftp.mozilla.org/pub/firefox/releases/162.0/linux-x86_64/en-US/firefox-162.0.tar.xz"
# SKIP: Mozilla publishes SHA512SUMS, not SHA256SUMS.  The hash is checked
# below, so a damaged or replaced tarball still stops the build.
sha256=SKIP
sha512=f268bbb87f3edda1ddc4dd6c512c08bce6814a47b61b99ee1d3a64cb3c0888ac51b7b99da15378daf9974a29935fdad66c4a2ae6ddee32fc42ab9a5914f0f9e2
depends="gtk3 glib pango cairo gdk-pixbuf harfbuzz fontconfig freetype libpng dbus libX11 libxcb libXcomposite libXdamage libXext libXfixes libXrandr libXrender libXt libxkbcommon libXtst libXi"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_file=$CACHE/$(basename "${url%%\?*}")
echo "$sha512  $_file" | sha512sum -c - >/dev/null 2>&1 ||
	deb_die "sha512 mismatch: $_file"

_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/opt/firefox" "$stage/usr/bin" \
	"$stage/usr/share/applications" \
	"$stage/usr/share/icons/hicolor/128x128/apps"

cp -a "$_src/." "$stage/opt/firefox/"
[ -x "$stage/opt/firefox/firefox" ] ||
	deb_die "the tarball holds no /opt/firefox/firefox launcher"

# launcher names used by desktop files and by scripts on other distros
ln -sf /opt/firefox/firefox "$stage/usr/bin/firefox"
ln -sf /opt/firefox/firefox "$stage/usr/bin/firefox-bin"

if [ -f "$_src/browser/chrome/icons/default/default128.png" ]; then
	install -m644 "$_src/browser/chrome/icons/default/default128.png" \
		"$stage/usr/share/icons/hicolor/128x128/apps/firefox.png"
fi

cat > "$stage/usr/share/applications/firefox.desktop" <<'EOS'
[Desktop Entry]
Version=1.0
Name=Firefox
GenericName=Web Browser
Comment=Browse the World Wide Web
Exec=firefox %u
Icon=firefox
Terminal=false
Type=Application
Categories=Network;WebBrowser;
MimeType=text/html;text/xml;application/xhtml+xml;application/xml;x-scheme-handler/http;x-scheme-handler/https;
StartupNotify=true
Actions=new-window;new-private-window;

[Desktop Action new-window]
Name=New Window
Exec=firefox --new-window %u

[Desktop Action new-private-window]
Name=New Private Window
Exec=firefox --private-window %u
EOS
chmod 0644 "$stage/usr/share/applications/firefox.desktop"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
