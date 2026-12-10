#!/bin/sh -e
# lightdm - the display manager, for SysVinit.
#
# Hand-written, because a tarball install is not enough:
#
#   1. lightdm user and group              (DEBIAN/postinst)
#   2. /etc/lightdm/lightdm.conf and users.conf
#   3. SysVinit script /etc/rc.d/init.d/lightdm
#
# This ships the daemon only.  LightDM needs a separate greeter to draw the
# login screen; the recommended one is lightdm-gtk-greeter (BLFS chapter 27),
# and lightdm.conf below is set up for it.  Without a greeter LightDM starts and
# shows a blank screen.
#
# Build dependencies that no table in this tree lists, so install them first
# from BLFS by hand: Linux-PAM (ch. 4), libgcrypt (ch. 9), polkit (ch. 4),
# libxklavier (ch. 25) and libXaw (ch. 24).  The compiler stops with
# "Package requirements ... were not met" and names what is gone.
#
# No systemd: configure is told so, and the start comes from the SysVinit
# script, not from a unit.

pkgname=lightdm
pkgver=1.32.0
arch=amd64
section=x11
pkgdesc="A lightweight, cross-desktop display manager (SysVinit)"
url="https://github.com/canonical/lightdm/releases/download/1.32.0/lightdm-1.32.0.tar.xz"
sha256=12f5ab432748f0387c7cf8b94430495a558a035a4f8465e5181af6faff133e4b
depends="glib libX11 libxcb dbus libXau libXdmcp"
confs="--libdir=/usr/lib --with-greeter-user=lightdm --with-greeter-session=lightdm-gtk-greeter --disable-tests"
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

# --- SysVinit service ------------------------------------------------------
install -d "$stage/etc/rc.d/init.d"
cat > "$stage/etc/rc.d/init.d/lightdm" <<'EOS'
#!/bin/sh
### BEGIN INIT INFO
# Provides:            lightdm
# Required-Start:      $local_fs $remote_fs $syslog $network
# Required-Stop:       $local_fs $remote_fs $syslog $network
# Should-Start:        dbus
# Should-Stop:         dbus
# Default-Start:       3 4 5
# Default-Stop:        0 1 2 6
# Short-Description:   LightDM display manager
### END INIT INFO

. /lib/lsb/init-functions

case "${1}" in
	start)
		log_info_msg "Starting LightDM display manager..."
		start_daemon /usr/sbin/lightdm
		evaluate_retval
		;;
	stop)
		log_info_msg "Stopping LightDM display manager..."
		killproc -TERM /usr/sbin/lightdm
		evaluate_retval
		;;
	restart)
		"${0}" stop
		sleep 1
		"${0}" start
		;;
	reload|force-reload)
		killproc -HUP /usr/sbin/lightdm
		evaluate_retval
		;;
	status)
		statusproc /usr/sbin/lightdm
		;;
	*)
		echo "usage: ${0} {start|stop|restart|reload|status}"
		exit 2
		;;
esac
EOS
chmod 0755 "$stage/etc/rc.d/init.d/lightdm"

# --- configuration ---------------------------------------------------------
install -d "$stage/etc/lightdm"
cat > "$stage/etc/lightdm/lightdm.conf" <<'EOS'
# LightDM configuration for StormFS (SysVinit).
#
# The greeter must be installed: lightdm-gtk-greeter.
# Start at boot with:  ln -s ../init.d/lightdm /etc/rc.d/rc5.d/S90lightdm
#
# Uncomment [Seat:*] to change any setting.

[LightDM]
#start-default-seat=true
#run-directory=/run/lightdm

[Seat:*]
#greeter-session=lightdm-gtk-greeter
#session-wrapper=/etc/X11/xinit/xinitrc
#user-session=xfce
#xserver-command=X

# Unattended live-session login used by the ISO: a live user with no password.
# Comment these out for an installed system.
#autologin-user=stormfs
#autologin-user-timeout=0
#autologin-session=xfce
EOS

cat > "$stage/etc/lightdm/users.conf" <<'EOS'
# Users shown in the greeter.
[UserList]
minimum-uid=1000
hidden-users=nobody nobody4 noaccess
hidden-shells=/bin/false /usr/sbin/nologin /sbin/nologin
EOS

# --- state directories -----------------------------------------------------
install -d "$stage/var/lib/lightdm" "$stage/var/log/lightdm"

# --- postinst: user, groups, directories -----------------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

# LightDM drops privileges to this user when it runs the greeter.
getent group lightdm >/dev/null 2>&1 || groupadd -r lightdm
getent passwd lightdm >/dev/null 2>&1 || \
	useradd -r -g lightdm -d /var/lib/lightdm -s /bin/false lightdm

install -d -m 0755 /var/lib/lightdm /var/log/lightdm
chown lightdm:lightdm /var/lib/lightdm /var/log/lightdm
chmod 700 /var/lib/lightdm

cat <<'EOF'
lightdm: installed, but it needs a greeter to show a login screen:
             build lightdm-gtk-greeter   (BLFS chapter 27)
         Enable it at boot (SysVinit, runlevel 5):
             ln -s ../init.d/lightdm /etc/rc.d/rc5.d/S90lightdm
         and make runlevel 5 the default in /etc/inittab:
             id:5:initdefault:
EOF
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

# --- postrm: remove the boot links -----------------------------------------
cat > "$stage/DEBIAN/postrm" <<'EOS'
#!/bin/sh
set -e
rm -f /etc/rc.d/rc*.d/S*lightdm 2>/dev/null || true
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postrm"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
