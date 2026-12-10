#!/bin/sh -e
# mintstick - the Linux Mint USB image writer and USB stick formatter.
#
# Hand-written, because there is nothing to compile: it is Python 3 + GTK 3,
# and the install layout comes from the project's own debian/install file.  The
# recipe copies the modules, the commands, the .ui files, the desktop entries,
# the icons and the polkit actions into the staging tree.
#
# The tag is "master.mint27": Mint does not use numeric release versions for
# this project, so that string is the version.
#
# Run-time pieces that no table in this tree lists, so install them from BLFS by
# hand: pygobject3 (the GTK bindings for Python 3), polkit (ch. 4), p7zip and
# xdg-utils.  Without pygobject3 the window does not start.
#
# Formatting a stick also needs the filesystem tools (dosfstools, exfatprogs,
# ntfs-3g), and parted for a new partition table.  They are optional: mintstick
# opens and writes an image without them.

pkgname=mintstick
pkgver=master.mint27
arch=amd64
section=utils
pkgdesc="Write ISO images to USB sticks and format USB sticks (GTK, from Linux Mint)"
url="https://codeload.github.com/linuxmint/mintstick/tar.gz/refs/tags/master.mint27"
sha256=a3d682fecd8843093e7d64793cfcb07a87befb682ef595a4f5c4b92acd21eb99
depends="gtk3 dbus"
confs=""
patches=""

. /sources/apt-build/deb.sh

# codeload serves a tar.gz with no file extension, and deb_unpack picks the
# archive type from the file name.  Fetch it once, keep it under a name that
# says tar.gz, then let deb_unpack read that name.
_arch="mintstick-$pkgver.tar.gz"
if [ ! -f "$CACHE/$_arch" ]; then
	deb_fetch "$url" "$sha256"
	_srcname=$(basename "$url")
	mv "$CACHE/$_srcname" "$CACHE/$_arch"
fi
url=$_arch
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

# python modules and the .ui files they load at run time
install -d "$stage/usr/lib/mintstick" "$stage/usr/share/mintstick"
install -m644 "$_src"/lib/*.py "$stage/usr/lib/mintstick/"
install -m644 "$_src"/share/mintstick/*.ui "$stage/usr/share/mintstick/"

# commands
install -d "$stage/usr/bin"
install -m755 "$_src"/mintstick "$_src"/bin/* "$stage/usr/bin/"

# desktop entries, icons, polkit actions, file manager actions
install -d "$stage/usr/share/applications"
install -m644 "$_src"/share/applications/*.desktop "$stage/usr/share/applications/"

install -d "$stage/usr/share/polkit-1/actions"
install -m644 "$_src"/share/polkit/*.policy "$stage/usr/share/polkit-1/actions/"

cp -a "$_src/share/icons" "$stage/usr/share/"
install -d "$stage/usr/share/nemo/actions"
install -m644 "$_src"/share/nemo/actions/*.nemo_action \
	"$stage/usr/share/nemo/actions/" 2>/dev/null || true
install -d "$stage/usr/share/kde4/apps/solid/actions"
install -m644 "$_src"/share/kde4/*.desktop \
	"$stage/usr/share/kde4/apps/solid/actions/" 2>/dev/null || true

# The policy files must name the command as installed.  Upstream already uses
# /usr/bin/mintstick; this rewrites the old Linux Mint path if a release has it.
grep -rl '/usr/lib/linuxmint' "$stage/usr/share/polkit-1/actions" 2>/dev/null |
	while IFS= read -r f; do
		sed -i 's|/usr/lib/linuxmint/mintstick|/usr/bin|g' "$f"
	done || true

# man page from the Debian packaging
install -d "$stage/usr/share/man/man1"
[ -f "$_src/debian/mintstick.1" ] &&
	install -m644 "$_src/debian/mintstick.1" "$stage/usr/share/man/man1/"

[ -x "$stage/usr/bin/mintstick" ] ||
	deb_die "the tarball holds no mintstick command"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
