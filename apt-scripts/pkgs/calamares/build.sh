#!/bin/sh -e
# calamares - the installer used by the StormFS ISO.
#
# Hand-written: Calamares uses cmake, prefers Qt6 when Qt6Core is present and
# falls back to Qt5, and its package configuration is NOT installed here.
# ../blfs-scripts/calamares/install-preset.sh copies the StormFS preset into
# /etc/calamares instead ("apt.sh installer" runs it after this package).
#
# Build dependencies that no table in this tree lists, so install them from
# BLFS by hand before this recipe: KDE Frameworks (ch. 28), yaml-cpp (ch. 12),
# kpmcore (ch. 12), boost (ch. 12), parted (ch. 5) and polkit-qt (ch. 25).
# Qt6 comes from pkgs/qtbase; Qt5 works too if that set is installed.
# cmake names the first one it cannot find.
#
# No systemd: Calamares does not need it.  The SysV service enabling that would
# come from services-systemd is done by a shellprocess instance
# (modules/shellprocess@sysv-services.conf).

pkgname=calamares
pkgver=3.3.14
arch=amd64
section=admin
pkgdesc="Distribution-independent installer framework"
url="https://github.com/calamares/calamares/releases/download/v3.3.14/calamares-3.3.14.tar.gz"
sha256=5547f80db067dea923ae693ba6bb88eb2b2eeac1da3ebec42fce453e31c290c0
depends="qtbase"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_patches "$_src"

cd "$_src"

# Qt6 is preferred when present; CALAMARES_QT6=0|1 overrides the guess.
qt6=${CALAMARES_QT6:-auto}
if [ "$qt6" = auto ]; then
	if pkg-config --exists Qt6Core 2>/dev/null; then qt6=1; else qt6=0; fi
fi
if [ "$qt6" = 1 ]; then _qt6=ON; else _qt6=OFF; fi
deb_msg "building with WITH_QT6=$_qt6"

cmake -S . -B build -G Ninja \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_INSTALL_PREFIX=/usr \
	-DCMAKE_INSTALL_SYSCONFDIR=/etc \
	-DINSTALL_CONFIG=OFF \
	-DWITH_QT6="$_qt6" \
	-DBUILD_TESTING=OFF
ninja -C build

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
DESTDIR="$stage" ninja -C build install

# The stock sample settings stay out of the active path: install-preset.sh owns
# /etc/calamares/branding and /etc/calamares/modules.
install -d "$stage/usr/share/doc/$pkgname"
if [ -f settings.conf ]; then
	install -m644 settings.conf "$stage/usr/share/doc/$pkgname/settings.conf.example"
fi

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
