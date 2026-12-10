#!/bin/sh -e
# qtbase - Qt6 Core, Gui, Widgets and Network.
#
# Hand-written, because Qt's configure script must be told its features; a
# generated port calls cmake and leaves them to auto-detection, so the result
# depends on what happens to be installed on the build machine.
#
# Built from the qtbase module, not the 424 MB qt-everywhere tree, because that
# is all the Qt6 tools in this system use.  Switches:
#
#   -no-opengl      no Mesa and no libglvnd in this system, so OpenGL,
#                   OpenGL ES and QtOpenGLWidgets are built out instead of
#                   being detected.  Nothing here renders with GL.
#   -openssl-linked the LFS base builds openssl, so Qt links it and QtNetwork
#                   has HTTPS.  Configure stops with an error if it is gone,
#                   instead of silently building a Qt without TLS.
#   -system-sqlite  the LFS base builds sqlite; use it, not the bundled copy.
#   -dbus-linked    dbus comes from the x11 group; link it for QtDBus.
#   -nomake examples -nomake tests keep the tree small.
#   -no-rpath -no-sbom -syslog follow BLFS: no install-time rpath, no SBOM
#                   file, and Qt warnings go to syslog.
#
# zlib, openssl and sqlite are base packages, not deb packages, so they are not
# in Depends.  Full Qt6 is 14 SBU and 60 GB of disk; this recipe is one module.

pkgname=qtbase
pkgver=6.12.1
arch=amd64
section=libs
pkgdesc="Qt6 Core, Gui, Widgets and Network (qtbase module)"
url="https://download.qt.io/archive/qt/6.12/6.12.1/submodules/qtbase-everywhere-src-6.12.1.tar.xz"
sha256=cd837bb9fd631e20439a04eaa0c2f252f19ad92fdf5adf10229d0fbc2fab2d53
depends="glib libX11 libxcb xcb-util xcb-util-image xcb-util-keysyms xcb-util-renderutil xcb-util-wm xcb-util-cursor libxkbcommon fontconfig freetype harfbuzz libpng dbus"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_patches "$_src"

cd "$_src"
./configure -prefix /usr                 \
	-sysconfdir /etc/xdg            \
	-dbus-linked                    \
	-openssl-linked                 \
	-system-sqlite                  \
	-no-opengl                      \
	-nomake examples                \
	-nomake tests                   \
	-no-rpath                       \
	-no-sbom                        \
	-syslog
ninja

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
DESTDIR="$stage" ninja install

# --- postinst: refresh the loader cache ------------------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e
if [ -x /sbin/ldconfig ]; then /sbin/ldconfig; fi
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
