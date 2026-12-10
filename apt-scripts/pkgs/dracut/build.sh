#!/bin/sh -e
# dracut - the initramfs (initrd) builder the bootloader loads with the kernel.
#
# Hand-written: dracut is a shell program, not a compiled library.  configure
# writes the paths, make install copies the modules.  It has its own configure
# script, so the recipe calls it directly instead of the generic template.
#
# An LFS base system normally boots the kernel directly.  This system needs an
# initramfs for three reasons:
#   * the root filesystem can be LUKS, LVM or Btrfs with subvolumes,
#   * the ISO boots a live squashfs and needs the dmsquash-live module,
#   * udev must load the storage driver before / is mounted on some hardware.
#
# No systemd: the unit files that make install would place for systemd are
# removed from the staging tree, and the dracut modules that only make sense on
# systemd are skipped at run time.  The SysVinit system boots from the modules
# that dracut's own init runs.
#
# Runtime needs: bash, cpio, kmod (modprobe), util-linux (mount, blkid),
# udev (udevadm) and the compressors.  All of them are base packages, not
# packages this tree builds, so Depends stays empty.

pkgname=dracut
pkgver=113
arch=amd64
section=admin
pkgdesc="Event driven initramfs infrastructure (dracut-ng)"
url="https://github.com/dracut-ng/dracut-ng/archive/refs/tags/113.tar.gz"
sha256=a476ed20c8675ab6fd760a8210b2393afca0321d411747f3976f54fbb4b436b3
depends=""
confs="--libdir=/usr/lib"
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

# No systemd units, whatever the build machine had installed.
rm -rf "$stage/usr/lib/systemd"

# A default config file, so "dracut --force" with no arguments works.
install -d "$stage/etc/dracut.conf.d"
cat > "$stage/etc/dracut.conf.d/stormfs.conf" <<'EOS'
# StormFS defaults.
#
# hostonly="no" builds one initramfs that boots on any machine of this
# architecture, which is what an install medium and a moved disk need.
# Switch it to "yes" to cut size on a machine that never changes hardware.
hostonly="no"
compress="xz"
# Quiet boot unless the user asks for rd.debug on the kernel command line.
quiet="yes"
EOS

# Helper for "../blfs-scripts/blfs.sh initramfs" and for package upgrades.
install -d "$stage/usr/lib/stormfs"
cat > "$stage/usr/lib/stormfs/initramfs.sh" <<'EOS'
#!/bin/sh
# Build /boot/initramfs-<kver>.img for every installed kernel.
# Runs inside the target system.
set -eu
command -v dracut >/dev/null 2>&1 || { echo "initramfs: dracut is not installed" >&2; exit 1; }
found=0
for d in /lib/modules/* /usr/lib/modules/*; do
	[ -d "$d" ] || continue
	kver=$(basename "$d")
	case $kver in ''|'*') continue ;; esac
	echo "initramfs: $kver"
	dracut --force "/boot/initramfs-$kver.img" "$kver"
	found=1
done
[ "$found" = 1 ] || { echo "initramfs: no kernel modules found" >&2; exit 1; }
EOS
chmod 0755 "$stage/usr/lib/stormfs/initramfs.sh"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
