#!/bin/sh -e
# rustdesk-bin - RustDesk remote desktop, from the official .deb release.
#
# Hand-written, because the release is already a Debian package: there is
# nothing to compile and no tarball to unpack.  The upstream data tree is
# extracted into the staging directory with dpkg-deb, its systemd units are
# removed, and a SysVinit script takes their place: this system boots with
# SysVinit and the LFS bootscripts.
#
# Dependencies were read from librustdesk.so, not from the upstream control
# file: it claims libsystemd0 (no ELF in the package links it) and leaves out
# libva and the gstreamer libraries that the binary does link.  Only packages
# this tree packs are in Depends; libva, gstreamer, libpulse, alsa-lib and
# xdotool come from BLFS or by hand, and the NVIDIA capture libraries are
# dlopen'd, so they are optional.
#
# The binary was not run here.

pkgname=rustdesk-bin
pkgver=1.5.5
arch=amd64
section=net
pkgdesc="Open-source remote desktop client, written in Rust (binary release)"
url="https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-x86_64.deb"
sha256=9ba9e4f84956ddbe72199876d2b14380eadef4c604a0e6d203367c0a91a46df3
depends="gtk3 glib cairo pango freetype fontconfig dbus libX11 libxcb libXfixes libXtst libXi libXcursor libxkbcommon libdrm"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_deb=$CACHE/rustdesk-$pkgver-x86_64.deb
[ -f "$_deb" ] || deb_die "the rustdesk .deb did not arrive in $CACHE"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

deb_msg "unpack the release"
dpkg-deb -x "$_deb" "$stage" || deb_die "dpkg-deb could not unpack $_deb"

# The release ships systemd units, a tmpfiles rule and a sysusers rule.  None
# of them does anything on SysVinit, and a stale unit file is worse than none.
rm -rf "$stage/lib/systemd" "$stage/usr/lib/systemd" \
	"$stage/etc/systemd" "$stage/usr/lib/tmpfiles.d" \
	"$stage/usr/lib/sysusers.d"

# The .deb has no /usr/bin/rustdesk; its own postinst makes the link, and the
# desktop file calls "rustdesk" from PATH.
install -d "$stage/usr/bin"
ln -sf /usr/share/rustdesk/rustdesk "$stage/usr/bin/rustdesk"

# --- SysVinit service ------------------------------------------------------
install -d "$stage/etc/rc.d/init.d"
cat > "$stage/etc/rc.d/init.d/rustdesk" <<'EOS'
#!/bin/sh
### BEGIN INIT INFO
# Provides:          rustdesk
# Required-Start:    $network $local_fs $remote_fs
# Required-Stop:     $network $local_fs $remote_fs
# Default-Start:     2 3 4 5
# Default-Stop:      0 1 6
# Short-Description: RustDesk background service
### END INIT INFO

PIDFILE=/run/rustdesk.pid

case "$1" in
	start)
		echo "Starting RustDesk service"
		/usr/bin/rustdesk --service >/dev/null 2>&1 &
		echo $! > "$PIDFILE"
		;;
	stop)
		echo "Stopping RustDesk service"
		/usr/bin/rustdesk --service-stop 2>/dev/null || true
		[ -f "$PIDFILE" ] && kill "$(cat "$PIDFILE")" 2>/dev/null
		rm -f "$PIDFILE"
		;;
	restart) "$0" stop; sleep 1; "$0" start ;;
	status)  /usr/bin/rustdesk --service-status 2>/dev/null || true ;;
	*)       echo "usage: $0 {start|stop|restart|status}"; exit 1 ;;
esac
EOS
chmod 0755 "$stage/etc/rc.d/init.d/rustdesk"

for rl in 2 3 4 5; do
	install -d "$stage/etc/rc.d/rc${rl}.d"
	ln -sf ../init.d/rustdesk "$stage/etc/rc.d/rc${rl}.d/S95rustdesk"
done
for rl in 0 1 6; do
	install -d "$stage/etc/rc.d/rc${rl}.d"
	ln -sf ../init.d/rustdesk "$stage/etc/rc.d/rc${rl}.d/K10rustdesk"
done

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
