#!/bin/sh -e
# virtualbox - Oracle VirtualBox from the official all-in-one .run installer.
#
# Hand-written, because the .run is self-extracting: "--extract" unpacks the
# same file tree that install.sh would copy to /opt/VirtualBox, and this recipe
# copies it by hand.  install.sh is not run: it insists on building the kernel
# module against the *running* kernel, which is the host during a chroot build.
#
# The module is built on the target machine, once, with
#
#     /sbin/vboxconfig
#
# The SysVinit script below runs that at boot, so DKMS is not needed and a
# kernel update costs one "service vboxdrv restart".  Qt is bundled inside the
# .run, and no systemd unit is installed.
#
# The .run is not a tarball, so deb_unpack cannot read it: the file is fetched
# and extracted directly.
#
# Needs from the host: a kernel tree at /lib/modules/$(uname -r)/build when
# "service vboxdrv start" runs, and the vboxusers group (postinst makes it).
# The binaries were not run here.

pkgname=virtualbox
pkgver=7.2.22
arch=amd64
section=misc
pkgdesc="Powerful x86 virtualization for enterprise as well as home use"
url="https://download.virtualbox.org/virtualbox/7.2.22/VirtualBox-7.2.22-175245-Linux_amd64.run"
sha256=cdaa722cbb751b812119b6b35f5601b3bb64afdc4726936ffe5824128a3ee7db
depends="dbus glib libX11 libXext libXinerama libXcursor libXrandr libXfixes libXmu libXt libXi libxkbcommon fontconfig freetype libpng libdrm"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_run=$CACHE/$(basename "$url")

# --- extract the .run ------------------------------------------------------
rm -rf "$BASE/vbx"
mkdir -p "$BASE/vbx"
sh "$_run" --extract --target "$BASE/vbx" --nox11 ||
	deb_die "the VirtualBox .run did not extract"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/opt/VirtualBox" "$stage/usr/bin" \
	"$stage/usr/share/applications" \
	"$stage/usr/share/icons/hicolor/48x48/apps" \
	"$stage/etc/rc.d/init.d" "$stage/usr/sbin"

cp -a "$BASE/vbx/." "$stage/opt/VirtualBox/"
# Both scripts want to run as root on a live system; the tarball is already
# unpacked, so they are noise.
rm -f "$stage/opt/VirtualBox/install.sh" "$stage/opt/VirtualBox/runasroot.sh"

# --- front ends and helpers ------------------------------------------------
for bin in VirtualBox VBoxManage VBoxHeadless VBoxSDL VBoxBFE \
	VBoxNetAdpCtl VBoxNetDHCP VBoxNetNAT VBoxExtPackHelperApp \
	VBoxTestOGL VBoxSVC VBoxBalloonCtrl VirtualBoxVM; do
	[ -x "$stage/opt/VirtualBox/$bin" ] || continue
	ln -sf "/opt/VirtualBox/$bin" "$stage/usr/bin/$bin"
done

# vboxdrv.sh expects /sbin/vboxconfig; give it a stable name.
cat > "$stage/usr/sbin/vboxconfig" <<'EOS'
#!/bin/sh
exec /opt/VirtualBox/vboxdrv.sh "$@"
EOS
chmod 0755 "$stage/usr/sbin/vboxconfig"
ln -sf /usr/sbin/vboxconfig "$stage/usr/bin/vboxconfig"

# --- SysVinit service: build and load the module, unload on stop ------------
cat > "$stage/etc/rc.d/init.d/vboxdrv" <<'EOS'
#!/bin/sh
### BEGIN INIT INFO
# Provides:          vboxdrv
# Required-Start:    $local_fs
# Required-Stop:     $local_fs
# Default-Start:     2 3 4 5
# Default-Stop:      0 1 6
# Short-Description: VirtualBox kernel module
### END INIT INFO
. /lib/lsb/init-functions 2>/dev/null || true

case "$1" in
	start)   /opt/VirtualBox/vboxdrv.sh setup ;;
	stop)    /opt/VirtualBox/vboxdrv.sh stop ;;
	restart) /opt/VirtualBox/vboxdrv.sh stop; /opt/VirtualBox/vboxdrv.sh setup ;;
	status)  /opt/VirtualBox/vboxdrv.sh status ;;
	*)       echo "usage: $0 {start|stop|restart|status}"; exit 1 ;;
esac
EOS
chmod 0755 "$stage/etc/rc.d/init.d/vboxdrv"

for rl in 2 3 4 5; do
	install -d "$stage/etc/rc.d/rc${rl}.d"
	ln -sf ../init.d/vboxdrv "$stage/etc/rc.d/rc${rl}.d/S60vboxdrv"
done
for rl in 0 1 6; do
	install -d "$stage/etc/rc.d/rc${rl}.d"
	ln -sf ../init.d/vboxdrv "$stage/etc/rc.d/rc${rl}.d/K40vboxdrv"
done

# --- icon and desktop entry ------------------------------------------------
icon=$(find "$stage/opt/VirtualBox/icons" -name 'virtualbox.png' 2>/dev/null |
	head -n1)
if [ -n "$icon" ]; then
	install -m644 "$icon" \
		"$stage/usr/share/icons/hicolor/48x48/apps/virtualbox.png"
fi

cat > "$stage/usr/share/applications/virtualbox.desktop" <<'EOS'
[Desktop Entry]
Name=Oracle VM VirtualBox
GenericName=Virtual Machine
Comment=Run several virtual systems on a single host computer
Exec=VirtualBox %U
TryExec=VirtualBox
Icon=virtualbox
Type=Application
Categories=System;Emulator;
Keywords=virtualization;virtual machine;vm;
StartupNotify=true
EOS
chmod 0644 "$stage/usr/share/applications/virtualbox.desktop"

# --- postinst: the vboxusers group -----------------------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

# The front end adds the user who may start a VM to this group.
getent group vboxusers >/dev/null 2>&1 || groupadd -r vboxusers

cat <<'EOF'
virtualbox: installed.  Build and load the kernel module once:
             /sbin/vboxconfig
         and enable it at boot (SysVinit):
             ln -s ../init.d/vboxdrv /etc/rc.d/rc5.d/S60vboxdrv
         (the package already links runlevels 2-5, so a fresh install is set)
         A new user needs the vboxusers group, then a new login:
             usermod -aG vboxusers <user>
EOF
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

cat > "$stage/DEBIAN/postrm" <<'EOS'
#!/bin/sh
set -e
rm -f /etc/rc.d/rc*.d/[SK]*vboxdrv 2>/dev/null || true
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postrm"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
