#!/bin/sh
# sysv-enable.sh <target-root>
#
# Create the SysVinit runlevel links for the services this distribution ships.
#
# The LFS bootscripts layout:
#   /etc/rc.d/init.d/<service>        the script
#   /etc/rc.d/rc<level>.d/S<nn><svc>  start link, nn = start order
#   /etc/rc.d/rc<level>.d/K<nn><svc>  stop link
#
# Links point to ../init.d/<service>, so they stay valid when /etc is copied.
# A service whose init script is missing is skipped, not an error.
set -eu

root=${1:-}
if [ -z "$root" ] || [ ! -d "$root" ]; then
	echo "sysv-enable: no target root given" >&2
	exit 1
fi

initd="$root/etc/rc.d/init.d"
if [ ! -d "$initd" ]; then
	echo "sysv-enable: $initd not found; this is not an LFS bootscript system"
	exit 0
fi

link_service() {
	svc=$1
	start=$2
	[ -x "$initd/$svc" ] || { echo "sysv-enable: skip $svc (no init script)"; return 0; }
	for lvl in 2 3 4 5; do
		d="$root/etc/rc.d/rc$lvl.d"
		mkdir -p "$d"
		ln -sfn "../init.d/$svc" "$d/S$start$svc"
	done
	stop=$((100 - start))
	stop=$(printf '%02d' "$stop")
	for lvl in 0 1 6; do
		d="$root/etc/rc.d/rc$lvl.d"
		mkdir -p "$d"
		ln -sfn "../init.d/$svc" "$d/K$stop$svc"
	done
	echo "sysv-enable: $svc -> runlevels 2-5 (S$start), stop K$stop"
}

# Start order matters: dbus first, then hardware and printing, the network,
# and the display manager last.
link_service dbus 10
link_service alsa 25
link_service cups 40
link_service bluetooth 45
link_service networkmanager 50
link_service network 50
link_service lightdm 90

# The installed system must boot into runlevel 5, which starts LightDM.
# LFS ships the default runlevel in /etc/inittab ("id:3:initdefault:").
inittab="$root/etc/inittab"
if [ -f "$inittab" ]; then
	if grep -q '^id:3:initdefault:' "$inittab"; then
		sed -i 's/^id:3:initdefault:/id:5:initdefault:/' "$inittab"
		echo "sysv-enable: default runlevel set to 5 in /etc/inittab"
	fi
elif [ ! -f "$inittab" ]; then
	echo "sysv-enable: warning: no /etc/inittab in the target" >&2
fi

echo "sysv-enable: done"
