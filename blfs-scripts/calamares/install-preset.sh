#!/bin/sh
# install-preset.sh <rootfs>
#
# Copy the StormFS Calamares preset into an LFS root filesystem.
#
# Called by blfs-scripts/blfs.sh as:
#     sh blfs-scripts/calamares/install-preset.sh /mnt/lfs
#
# It replaces /etc/calamares/{settings.conf,branding,modules,scripts} with the
# files in this directory.  It is idempotent: run it again after editing a
# module and the target gets the new version.
#
# Ownership is root:root when the caller is root; permissions are 0755 for
# scripts, 0644 for everything else.
set -eu

root=${1:-}
if [ -z "$root" ]; then
	echo "usage: install-preset.sh <rootfs>" >&2
	exit 2
fi
if [ ! -d "$root/etc" ]; then
	echo "install-preset: $root/etc does not exist - is this a built system?" >&2
	exit 1
fi

src=$(cd "$(dirname "$0")" && pwd)
dst="$root/etc/calamares"

# Everything the preset needs must be here before anything is replaced, so a
# half-copied preset can never land in the target.
for f in settings.conf branding/storm/branding.desc branding/storm/show.qml \
	branding/storm/logo.png branding/storm/welcome.png \
	modules/bootloader.conf modules/unpackfs.conf \
	modules/shellprocess@pacman.conf modules/shellprocess@sysv-services.conf \
	scripts/pacman-target.sh scripts/sysv-enable.sh scripts/initramfs-rebuild.sh; do
	[ -f "$src/$f" ] || { echo "install-preset: missing $src/$f" >&2; exit 1; }
done

# componentName in branding.desc must equal the branding directory name.
comp=$(awk -F': *' '/^componentName:/ {print $2; exit}' "$src/branding/storm/branding.desc")
if [ "$comp" != "storm" ]; then
	echo "install-preset: branding.desc componentName is '$comp', expected 'storm'" >&2
	exit 1
fi

# A systemd-only installer cannot work on this system.  Comments are allowed to
# mention systemctl (to explain why it is absent); only real settings matter.
hits=$(grep -rn 'systemctl' "$src/modules" | grep -v ':[0-9]*:[[:space:]]*#' || true)
if [ -n "$hits" ]; then
	echo "install-preset: warning: a module config uses systemctl" >&2
	echo "$hits" >&2
fi

mkdir -p "$dst"
rm -rf "$dst/branding" "$dst/modules" "$dst/scripts"
cp -a "$src/branding" "$src/modules" "$src/scripts" "$dst/"
cp -f "$src/settings.conf" "$dst/settings.conf"

# Starter package list for the pacman step; keep an existing one.
if [ -f "$src/stormfs-packages.conf" ] && [ ! -f "$dst/stormfs-packages.conf" ]; then
	cp -f "$src/stormfs-packages.conf" "$dst/stormfs-packages.conf"
fi

chmod 0755 "$dst"/scripts/*.sh
find "$dst" -type f ! -name '*.sh' -exec chmod 0644 {} +

if [ "$(id -u)" = 0 ]; then
	chown -R root:root "$dst"
fi

echo "install-preset: installed into $dst"
echo "  settings.conf     $(grep -c '^' "$dst/settings.conf") lines"
echo "  branding          $(ls "$dst/branding" | tr '\n' ' ')"
echo "  modules           $(ls "$dst/modules" | wc -l) files"
echo "  scripts           $(ls "$dst/scripts" | tr '\n' ' ')"
echo "install-preset: make sure the live system has calamares installed and"
echo "                that /run/stormfs/rootfs.squashfs exists (iso/mkiso.sh)"
