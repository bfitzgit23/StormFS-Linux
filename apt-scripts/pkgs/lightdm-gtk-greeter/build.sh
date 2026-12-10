#!/bin/sh -e
# lightdm-gtk-greeter - the GTK greeter that draws the LightDM login screen.
#
# Hand-written, because the tarball alone leaves the greeter half-done:
#
#   1. /usr/share/xgreeters/lightdm-gtk-greeter.desktop  (configure installs it,
#      and LightDM looks for the greeter there)
#   2. /etc/lightdm/lightdm-gtk-greeter.conf with the StormFS colours
#
# LightDM ships no greeter: without one it starts and shows a blank screen.
# lightdm.conf from pkgs/lightdm names this greeter as the session, so the two
# packages together are a working login screen.
#
# --disable-doc: the manual needs yelp-tools, which nothing else uses.  The
# greeter builds and runs without it.
#
# intltool and gettext are needed by the build, not at run time, so they are not
# in Depends.

pkgname=lightdm-gtk-greeter
pkgver=2.0.9
arch=amd64
section=x11
pkgdesc="GTK+ greeter for LightDM"
url="https://github.com/Xubuntu/lightdm-gtk-greeter/releases/download/lightdm-gtk-greeter-2.0.9/lightdm-gtk-greeter-2.0.9.tar.gz"
sha256=c8fdf198aa9a3f9d0dad0b48dfe23c2277b79107e8fcfc62965290f1081f645d
depends="lightdm gtk3"
confs="--disable-doc"
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_patches "$_src"
deb_build "$_src"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
(cd "$_src" && make DESTDIR="$stage" install)

# LightDM finds a greeter by the file in /usr/share/xgreeters.  A package named
# "greeter" that installs no greeter is the failure this check exists for.
if [ ! -f "$stage/usr/share/xgreeters/lightdm-gtk-greeter.desktop" ]; then
	deb_die "the build installed no /usr/share/xgreeters/lightdm-gtk-greeter.desktop"
fi

# --- configuration ---------------------------------------------------------
install -d "$stage/etc/lightdm"
cat > "$stage/etc/lightdm/lightdm-gtk-greeter.conf" <<'EOS'
[greeter]
theme-name = Adwaita
icon-theme-name = hicolor
font-name = Sans 10
xft-antialias = true
background = #0a192f
default-user-image = #avatar-default
indicators = ~host;~spacer;~clock;~spacer;~session;~power
EOS

# --- postinst: say how to switch the login screen on ------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

# lightdm.conf ships with greeter-session commented out; lightdm-gtk-greeter is
# LightDM's default, so this only has to be right when someone changed it.
if [ -f /etc/lightdm/lightdm.conf ]; then
	if ! grep -Eq '^[[:space:]]*greeter-session[[:space:]]*=[[:space:]]*lightdm-gtk-greeter' \
		/etc/lightdm/lightdm.conf; then
		echo "lightdm-gtk-greeter: /etc/lightdm/lightdm.conf does not set"
		echo "    greeter-session=lightdm-gtk-greeter"
		echo "    uncomment that line, or LightDM may start with another greeter."
	fi
fi

cat <<'EOF'
lightdm-gtk-greeter: installed.  Start the login screen at boot with:
    ln -s ../init.d/lightdm /etc/rc.d/rc5.d/S90lightdm
and runlevel 5 as the default in /etc/inittab (id:5:initdefault:).
EOF
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
