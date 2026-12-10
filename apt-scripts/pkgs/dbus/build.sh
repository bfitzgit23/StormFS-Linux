#!/bin/sh -e
# dbus - the system bus and the session bus, for SysVinit.
#
# Hand-written, because a tarball install is not enough:
#
#   1. messagebus user and group            (DEBIAN/postinst)
#   2. /etc/machine-id and /var/lib/dbus/machine-id
#   3. SysVinit script /etc/rc.d/init.d/dbus
#   4. rc2.d .. rc5.d start links
#
# Without 1 and 2 every desktop program that talks to the bus fails with
# "Failed to connect to socket /run/dbus/system_bus_socket".
#
# No systemd: configure is told so, and no unit files are shipped.

pkgname=dbus
pkgver=1.16.6
arch=amd64
section=utils
pkgdesc="Freedesktop.org message bus: system and session bus (SysVinit)"
url="https://dbus.freedesktop.org/releases/dbus/dbus-1.16.6.tar.xz"
sha256=b22886548ec21a2a8347b47f32f0b97ec911c4cac86c421dc1e9ac52ed4d354a
depends=""
confs="--libdir=/usr/lib --disable-systemd --disable-tests --disable-doxygen-docs --disable-xml-docs --disable-static --with-system-socket=/run/dbus/system_bus_socket --with-session-socket-dir=/tmp --with-system-pid-file=/run/dbus/pid --with-console-auth-dir=/run/console"
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)
deb_patches "$_src"
deb_build "$_src"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
deb_install "$_src" "$stage"

# --- SysVinit service -------------------------------------------------------
install -d "$stage/etc/rc.d/init.d"
cat > "$stage/etc/rc.d/init.d/dbus" <<'EOS'
#!/bin/sh
### BEGIN INIT INFO
# Provides:            dbus
# Required-Start:      $local_fs $remote_fs
# Required-Stop:       $local_fs $remote_fs
# Should-Start:        $syslog
# Should-Stop:         $syslog
# Default-Start:       2 3 4 5
# Default-Stop:        0 1 6
# Short-Description:   D-Bus system message bus
### END INIT INFO

. /lib/lsb/init-functions

case "${1}" in
	start)
		install -d -o messagebus -g messagebus -m 755 /run/dbus
		log_info_msg "Starting D-Bus system message bus..."
		start_daemon /usr/bin/dbus-daemon --system --nofork --nopidfile
		evaluate_retval
		;;
	stop)
		log_info_msg "Stopping D-Bus system message bus..."
		killproc -TERM /usr/bin/dbus-daemon
		evaluate_retval
		;;
	restart|force-reload)
		"${0}" stop
		sleep 1
		"${0}" start
		;;
	reload)
		killproc -HUP /usr/bin/dbus-daemon
		evaluate_retval
		;;
	status)
		statusproc /usr/bin/dbus-daemon
		;;
	*)
		echo "usage: ${0} {start|stop|restart|reload|status}"
		exit 2
		;;
esac
EOS
chmod 0755 "$stage/etc/rc.d/init.d/dbus"

install -d "$stage/var/lib/dbus" "$stage/etc/dbus-1/system.d" "$stage/etc/dbus-1/session.d"

# --- postinst: user, machine-id, boot links ---------------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

getent group messagebus >/dev/null 2>&1 || groupadd -r messagebus
getent passwd messagebus >/dev/null 2>&1 || \
	useradd -r -g messagebus -d /var/run/dbus -s /usr/sbin/nologin \
		-c "D-Bus Message Daemon User" messagebus

install -d -o messagebus -g messagebus -m 0755 /run/dbus
install -d -m 0755 /var/lib/dbus

if [ ! -s /etc/machine-id ]; then
	if command -v dbus-uuidgen >/dev/null 2>&1; then
		dbus-uuidgen > /etc/machine-id
	else
		od -An -N16 -tx1 /dev/urandom | tr -d ' \n' > /etc/machine-id
		echo >> /etc/machine-id
	fi
fi
[ -s /var/lib/dbus/machine-id ] || cp /etc/machine-id /var/lib/dbus/machine-id

for lvl in 2 3 4 5; do
	install -d "/etc/rc.d/rc${lvl}.d"
	ln -sf ../init.d/dbus "/etc/rc.d/rc${lvl}.d/S22dbus"
done

exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
