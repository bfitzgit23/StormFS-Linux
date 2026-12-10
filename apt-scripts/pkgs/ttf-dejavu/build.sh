#!/bin/sh -e
# ttf-dejavu - the DejaVu family.
#
# Hand-written, because there is nothing to compile: the release tarball holds
# the finished TTFs.  The recipe copies them into the staging tree and packs
# that.
#
# DejaVu Sans is what GTK and XFCE pick when a program asks for "Sans" and no
# other family is configured, and it carries the glyphs the interface needs
# (arrows, box drawing, symbols).  It sits next to ttf-liberation.
#
# postinst and postrm run fc-cache.

pkgname=ttf-dejavu
pkgver=2.37
arch=all
section=fonts
pkgdesc="DejaVu fonts: the default sans, serif and mono families for the desktop"
url="https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-2.37.tar.bz2"
sha256=fa9ca4d13871dd122f61258a80d01751d603b4d3ee14095d65453b4e846e17d7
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
# The TTFs live in ttf/ in this release and in the top directory in older
# ones; find them instead of guessing.
find "$_src" -maxdepth 2 -name '*.ttf' -print | while IFS= read -r f; do
	install -m644 "$f" "$stage/usr/share/fonts/TTF/"
done

ls "$stage/usr/share/fonts/TTF/"*.ttf >/dev/null 2>&1 ||
	deb_die "the tarball holds no .ttf files"

install -d "$stage/usr/share/licenses/$pkgname"
for f in "$_src"/LICENSE "$_src"/README.md; do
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
