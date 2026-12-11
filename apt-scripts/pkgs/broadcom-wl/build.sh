#!/bin/sh -e
# broadcom-wl - the proprietary Wi-Fi driver for BCM43xx cards (STA, "hybrid").
#
# Hand-written, because the kernel module must be built against one kernel
# source tree that the package cannot name, and because the module and its
# index have to be placed by hand.
#
# When it is needed: laptops with a Broadcom card that the in-kernel drivers
# handle badly: BCM4311, 4312, 4313, 4321, 4322, 43224, 43225, 43227, 43228,
# 4331, 4352, 4360, 43602.  Newer cards work with brcmfmac, which needs the
# firmware from linux-firmware and nothing from this package.
#
# Read this before building:
#   * The vendor source is from 2015 (6.30.223.271) and does not compile as it
#     ships.  patches/ holds the 23 patch files that make it compile against
#     the newer kernel APIs: timers, proc_ops, get_ds/set_fs, cfg80211
#     signatures, gcc and objtool changes, and the strscpy changes of 7.2.
#     They are the series of the Arch Linux broadcom-wl-dkms package (which
#     collects the Debian, Fedora and Arch fixes); see patches/README.
#   * NOT VERIFIED for this kernel.  The newest patch in the set is written
#     for Linux 7.2.  The base system builds 7.3.8, and nothing here was
#     compiled: this repository has no kernel tree and no gcc.  A change in
#     7.3 may still stop the build; the log then names the API, and the set
#     needs one more file.
#   * Kernel 4.14 and older hardware need no wl at all: use brcmsmac/b43 with
#     the firmware that linux-firmware already installs.
#   * The kernel must be built with CFG80211 and WIRELESS_EXT (both are in
#     defconfig), and the module must be signed or the kernel must allow
#     unsigned modules.
#
# One kernel only: /lib/modules/<kver>/build, the same rule as the nvidia
# package.  uname -r is not used, because the build runs in a chroot on another
# kernel.  glibc, gcc, make and kmod are base packages, so Depends is empty.
#
# The patch files are local (patches/ next to this script), so they are applied
# by hand and not through deb_patches, which fetches by URL.

pkgname=broadcom-wl
pkgver=6.30.223.271
arch=amd64
section=kernel
pkgdesc="Broadcom BCM43xx proprietary Wi-Fi driver (STA, hybrid)"
url="https://docs.broadcom.com/docs-and-downloads/docs/linux_sta/hybrid-v35_64-nodebug-pcoem-6_30_223_271.tar.gz"
sha256=5f79774d5beec8f7636b59c0fb07a03108eef1e3fd3245638b20858c714144be
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

_here=$(cd "$(dirname "$0")" && pwd)

deb_fetch "$url" "$sha256"

# The vendor tarball has no top directory, so it is unpacked here: deb_unpack
# takes the first directory it finds under $BASE/src, which for this archive is
# lib/, not the tree root.
rm -rf "$BASE/src"
mkdir -p "$BASE/src/wl"
tar -xf "$CACHE/$(basename "${url%%\?*}")" -C "$BASE/src/wl" ||
	deb_die "cannot unpack the wl tarball"
_src=$BASE/src/wl
cd "$_src"

# In name order: the series is cumulative, each file is written against the
# tree that the files before it produce.
for _p in "$_here"/patches/0*.patch; do
	deb_msg "patch $(basename "$_p")"
	patch -Np1 --no-backup-if-mismatch -i "$_p" ||
		deb_die "patch failed: $(basename "$_p"); the set needs an update"
done

# Two edits the Arch package also makes.  wlan0 instead of eth0 for the
# interface name, and GE_49 := 1 so the gcc 4.9+ flag test cannot fail on a
# newer gcc and drop -Wno-date-time.
sed -i -e '/BRCM_WLAN_IFNAME/s/eth/wlan/' src/wl/sys/wl_linux.c
sed -i -e '/GE_49 :=/s|:= .*|:= 1|' Makefile

# --- kernel modules --------------------------------------------------------
_kver=""
_ksrc=""
for d in $(ls -1d /lib/modules/* 2>/dev/null | sort -V -r); do
	if [ -e "$d/build/Makefile" ]; then
		_kver=$(basename "$d")
		_ksrc=$d/build
		break
	fi
done
[ -n "$_kver" ] || deb_die "no /lib/modules/*/build tree: build the kernel and keep its source"
deb_msg "building wl.ko for $_kver from $_ksrc"

# One job only: the Kbuild files in this source are not parallel-safe.
if ! make -C "$_ksrc" M="$_src" -j1 > "$BASE/src/wl-build.log" 2>&1; then
	tail -n 40 "$BASE/src/wl-build.log" >&2
	deb_die "the driver did not compile for kernel $_kver; the log names the API, add a patch for it"
fi

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

install -d "$stage/usr/lib/modules/$_kver/kernel/drivers/net/wireless/broadcom/wl"
ko=$(find "$_src" -name 'wl.ko' | head -n1)
[ -n "$ko" ] || deb_die "no wl.ko was built"
install -m644 "$ko" \
	"$stage/usr/lib/modules/$_kver/kernel/drivers/net/wireless/broadcom/wl/wl.ko"

# Module dependency index for that one kernel, as the nvidia package does it.
install -d "$stage/usr/lib/modules/$_kver"
depmod -b "$stage" "$_kver" 2>/dev/null || true

# The firmware this driver loads comes from linux-firmware.
install -d "$stage/usr/lib/firmware/brcm"
if [ -f "$_src/lib/LICENSE.txt" ]; then
	install -Dm644 "$_src/lib/LICENSE.txt" \
		"$stage/usr/share/licenses/$pkgname/LICENSE.txt"
fi

# Keep the open drivers out of the way, so wl can claim the card.
install -d "$stage/etc/modprobe.d"
cat > "$stage/etc/modprobe.d/broadcom-wl.conf" <<'EOF'
# broadcom-wl: the proprietary driver must win over the open ones.
# Remove this file when you switch back to brcmfmac, b43 or brcmsmac.
blacklist b43
blacklist b43legacy
blacklist ssb
blacklist bcma
blacklist brcmsmac
blacklist brcmfmac
EOF

# The same list file the pacman recipe ships.  On SysVinit nothing reads
# modules-load.d, so postinst also prints the rc.modules line to add.
install -d "$stage/etc/modules-load.d"
echo "wl" > "$stage/etc/modules-load.d/broadcom-wl.conf"

# --- postinst: module index, then the instructions ------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

kver=""
for d in $(ls -1d /lib/modules/* 2>/dev/null | sort -V -r); do
	if [ -d "$d" ]; then kver=$(basename "$d"); break; fi
done
if [ -n "$kver" ]; then depmod -a "$kver" 2>/dev/null || true; fi

echo "broadcom-wl: installed for kernel ${kver:-?}."
echo "             Load it with: modprobe wl"
echo "             At boot, add this to /etc/rc.d/rc.modules (SysVinit):"
echo "                 /sbin/modprobe wl"
echo "             /etc/modprobe.d/broadcom-wl.conf keeps b43/brcmfmac away."
echo "             Firmware blobs come from the linux-firmware package."
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

# --- postrm: stale module dependencies make the kernel warn --------------
cat > "$stage/DEBIAN/postrm" <<'EOS'
#!/bin/sh
set -e
for d in /lib/modules/*; do
	[ -d "$d" ] || continue
	depmod -a "$(basename "$d")" 2>/dev/null || true
done
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postrm"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
