#!/bin/sh
# Generated from the LFS book: chapter07/kernfs.xml
#
# The driver already bind-mounts /dev and mounts proc, sysfs and run before
# this step, so every mount here is a check.  Without the checks a second run
# stacks another mount on the same point and the unmount at the end of the
# stage leaves the rest behind.
set -e

LFS=${LFS:-/mnt/lfs}
mkdir -pv "$LFS"/{dev,proc,sys,run}
mountpoint -q "$LFS/dev" || mount -v --bind /dev "$LFS/dev"
mountpoint -q "$LFS/dev/pts" ||
	mount -vt devpts devpts -o gid=5,mode=0620 "$LFS/dev/pts"
mountpoint -q "$LFS/proc" || mount -vt proc proc "$LFS/proc"
mountpoint -q "$LFS/sys" || mount -vt sysfs sysfs "$LFS/sys"
mountpoint -q "$LFS/run" || mount -vt tmpfs tmpfs "$LFS/run"
if [ -h "$LFS/dev/shm" ]; then
  install -v -d -m 1777 "$LFS$(realpath /dev/shm)"
elif ! mountpoint -q "$LFS/dev/shm"; then
  mount -vt tmpfs -o nosuid,nodev tmpfs "$LFS/dev/shm"
fi
