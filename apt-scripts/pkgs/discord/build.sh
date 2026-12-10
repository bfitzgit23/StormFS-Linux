#!/bin/sh -e
# discord - the official Discord client, from Discord's .deb.
#
# Hand-written, because the source is a ready-made Debian package: the recipe
# unpacks it with `dpkg-deb -x` into the staging tree and repacks it with its
# own control file.  Nothing is compiled.
#
# Since the 1.0.17x series Discord's Linux .deb is a ~4.6 MB bootstrapper, not
# the full Electron application.  It ships /usr/share/discord/updater_bootstrap
# and the real ~100 MB payload is downloaded into the user's home on first
# launch.  There is no full offline tarball any more, so the package cannot
# avoid that first-run download.  Installing the package itself is offline.
#
# The .deb depends on systemd's libudev; the LFS base builds eudev, which
# provides the same libudev.so.1.  No systemd unit is installed or needed:
# Discord is an ordinary user application.

pkgname=discord
pkgver=1.0.173
arch=amd64
section=net
pkgdesc="All-in-one voice and text chat for gamers (official binary)"
url="https://stable.dl2.discordapp.net/distro/app/stable/linux/x64/1.0.173/Discord.deb"
sha256=719f5e39bcf7bc1d9de37b1556bf717410c0f7ab340b02d51eebfedc73506c62
depends="atk cairo dbus expat fontconfig freetype glib gtk3 pango gdk-pixbuf libnotify libX11 libxcb libXcomposite libXdamage libXext libXfixes libxkbcommon libXrandr libXrender libXtst libXi"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_file=$CACHE/$(basename "${url%%\?*}")

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

# -x unpacks the data member only: the vendor's own DEBIAN/ must not become
# this package's control directory.
dpkg-deb -x "$_file" "$stage" ||
	deb_die "dpkg-deb -x failed on $(basename "$_file")"
[ -f "$stage/usr/share/discord/discord" ] ||
	deb_die "the .deb holds no /usr/share/discord/discord"

# Linux Security Module profiles are not used on this target
rm -rf "$stage/etc/apparmor.d"
rmdir "$stage/etc" 2>/dev/null || true

# the .deb ships empty placeholder paths that the systemd postinst fills in;
# recreate them as working links
install -d "$stage/usr/bin" "$stage/usr/share/applications" \
	"$stage/usr/share/pixmaps"
ln -sf /usr/share/discord/discord "$stage/usr/bin/discord"
ln -sf /usr/share/discord/discord.desktop \
	"$stage/usr/share/applications/discord.desktop"
ln -sf /usr/share/discord/discord.png "$stage/usr/share/pixmaps/discord.png"

# make sure the launcher is executable after extraction
chmod 0755 "$stage/usr/share/discord/discord"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
