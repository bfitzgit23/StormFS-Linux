#!/bin/sh
# Generated from the LFS book: chapter07/creatingdirs.xml
#
# This step runs on the host, before the chroot exists, so every path carries
# $LFS.  Without the prefix it would create the directories on the host.
set -e

LFS=${LFS:-/mnt/lfs}
[ -d "$LFS/usr" ] || { echo "creatingdirs: no $LFS/usr; run stage 2 after layout.sh" >&2; exit 1; }

mkdir -pv "$LFS"/{boot,home,mnt,opt,srv}
mkdir -pv "$LFS"/etc/{opt,sysconfig}
mkdir -pv "$LFS"/lib/firmware
mkdir -pv "$LFS"/media/{floppy,cdrom}
mkdir -pv "$LFS"/usr/{,local/}{include,src}
mkdir -pv "$LFS"/usr/lib/locale
mkdir -pv "$LFS"/usr/local/{bin,lib,sbin}
mkdir -pv "$LFS"/usr/{,local/}share/{color,dict,doc,info,locale,man}
mkdir -pv "$LFS"/usr/{,local/}share/{misc,terminfo,zoneinfo}
mkdir -pv "$LFS"/usr/{,local/}share/man/man{1..8}
mkdir -pv "$LFS"/var/{cache,local,log,mail,opt,spool}
mkdir -pv "$LFS"/var/lib/{color,misc,locate}

# -f: an earlier run leaves these links in place.
ln -sfv /run "$LFS"/var/run
ln -sfv /run/lock "$LFS"/var/lock

install -dv -m 0750 "$LFS"/root
install -dv -m 1777 "$LFS"/tmp "$LFS"/var/tmp
