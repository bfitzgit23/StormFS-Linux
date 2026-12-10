#!/bin/sh -e
# chromium-bin - Chromium from the official Chromium snapshot build.
#
# Hand-written, because there is nothing to compile: Google publishes a
# continuous build for each revision, and it needs no toolchain at all.  BLFS
# builds Chromium from source: about 100 GB of disk, 20+ GB of RAM with lld and
# several hours.
#
# The version is the revision number, 1767915 (the 161.0.8211.0 Canary series).
# It is the only identifier the snapshot server exposes, and the download URL
# is pinned to it.
#
# The tree is self-contained: libEGL, libGLESv2, libvulkan and the SwiftShader
# fallback all live in /opt/chromium, so Mesa is only needed for hardware
# acceleration.
#
# The zip unpacks with unzip, which must be installed in the target (BLFS
# chapter 12).  Chromium also links NSS and NSPR, and neither the LFS base nor
# any table here builds them: build them from BLFS chapter 17 before the
# browser is expected to start.

pkgname=chromium-bin
pkgver=1767915
arch=amd64
section=net
pkgdesc="Chromium web browser (snapshot r1767915, 161.0.8211.0 series)"
url="https://commondatastorage.googleapis.com/chromium-browser-snapshots/Linux_x64/1767915/chrome-linux.zip"
sha256=5b0cab9f32373dd04079cfc11000e188fef581c975b2e666909e0ec4aeb5b7db
depends="expat libpng freetype fontconfig harfbuzz glib gtk3 pango cairo gdk-pixbuf atk dbus libnotify libX11 libxcb libXcomposite libXdamage libXext libXfixes libXrandr libXrender libxkbcommon libXtst libXi libXcursor libdrm"
confs=""
patches=""

. /sources/apt-build/deb.sh

command -v unzip >/dev/null 2>&1 ||
	deb_die "unzip is missing in the target: install it from BLFS chapter 12"

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/opt" "$stage/usr/bin" \
	"$stage/usr/share/applications" \
	"$stage/usr/share/icons/hicolor/48x48/apps"

cp -a "$_src" "$stage/opt/chromium"
[ -x "$stage/opt/chromium/chrome" ] ||
	deb_die "the zip holds no chrome binary"

# the setuid sandbox must be root-owned and mode 4755
if [ -f "$stage/opt/chromium/chrome_sandbox" ]; then
	chown root:root "$stage/opt/chromium/chrome_sandbox"
	chmod 4755 "$stage/opt/chromium/chrome_sandbox"
fi

ln -sf /opt/chromium/chrome "$stage/usr/bin/chromium"
ln -sf /opt/chromium/chrome "$stage/usr/bin/chromium-browser"

if [ -f "$stage/opt/chromium/product_logo_48.png" ]; then
	install -m644 "$stage/opt/chromium/product_logo_48.png" \
		"$stage/usr/share/icons/hicolor/48x48/apps/chromium.png"
fi

cat > "$stage/usr/share/applications/chromium.desktop" <<'EOS'
[Desktop Entry]
Version=1.0
Name=Chromium
GenericName=Web Browser
Comment=Access the Internet
Exec=chromium %U
Icon=chromium
Terminal=false
Type=Application
Categories=Network;WebBrowser;
MimeType=text/html;text/xml;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;
StartupNotify=true
Actions=new-window;new-private-window;

[Desktop Action new-window]
Name=New Window
Exec=chromium

[Desktop Action new-private-window]
Name=New Incognito Window
Exec=chromium --incognito
EOS
chmod 0644 "$stage/usr/share/applications/chromium.desktop"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
