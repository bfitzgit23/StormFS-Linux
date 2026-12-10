#!/bin/sh -e
# ttf-liberation - the base font set.
#
# Hand-written, because there is nothing to compile: the tarball holds the
# finished TTFs (the source tree needs fontforge to make them).  The recipe
# copies them into the staging tree and packs that.
#
# fontconfig ships no faces of its own.  Without a family, every GTK label is
# an empty box.  Sans, Serif and Mono here have the same metrics as Arial,
# Times New Roman and Courier New.
#
# postinst and postrm run fc-cache, so a new family appears without a reboot.

pkgname=ttf-liberation
pkgver=2.1.5
arch=all
section=fonts
pkgdesc="Liberation fonts: metric-compatible with Arial, Times New Roman and Courier"
url="https://github.com/liberationfonts/liberation-fonts/files/7261482/liberation-fonts-ttf-2.1.5.tar.gz"
sha256=7191c669bf38899f73a2094ed00f7b800553364f90e2637010a69c0e268f25d0
depends="fontconfig"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

install -d "$stage/usr/share/fonts/TTF"
for f in "$_src"/*.ttf; do
	[ -f "$f" ] || continue
	install -m644 "$f" "$stage/usr/share/fonts/TTF/"
done

# A font package with no faces is a name that does nothing.
ls "$stage/usr/share/fonts/TTF/"*.ttf >/dev/null 2>&1 ||
	deb_die "the tarball holds no .ttf files"

install -d "$stage/usr/share/licenses/$pkgname"
for f in "$_src"/LICENSE* "$_src"/COPYING*; do
	[ -f "$f" ] || continue
	install -m644 "$f" "$stage/usr/share/licenses/$pkgname/"
done

# --- postinst: refresh the font cache ---------------------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e
if command -v fc-cache >/dev/null 2>&1; then
	fc-cache -f >/dev/null 2>&1 || true
fi
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

cat > "$stage/DEBIAN/postrm" <<'EOS'
#!/bin/sh
set -e
if command -v fc-cache >/dev/null 2>&1; then
	fc-cache -f >/dev/null 2>&1 || true
fi
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postrm"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
