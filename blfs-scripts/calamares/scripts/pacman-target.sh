#!/bin/sh
# pacman-target.sh <target-root> [package-list]
#
# Install the packages listed in <package-list> into an already-unpacked
# target root with the host's pacman.  The target keeps its own pacman
# database, cache and log, so the result is identical to installing them
# inside a chroot.
#
# The list file is read line by line; "#" starts a comment and "[section]"
# lines are ignored, so the file can be grouped for humans.
#
# Exits 0 when there is nothing to do: an empty list is a normal install.
set -eu

root=${1:-}
list=${2:-/etc/calamares/stormfs-packages.conf}

if [ -z "$root" ] || [ ! -d "$root" ]; then
	echo "pacman-target: no target root given" >&2
	exit 1
fi

if [ ! -f "$list" ]; then
	echo "pacman-target: $list not found, no extra packages"
	exit 0
fi

pkgs=$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$list" |
	grep -v -e '^$' -e '^\[' | tr '\n' ' ')

if [ -z "$pkgs" ]; then
	echo "pacman-target: package list is empty, nothing to install"
	exit 0
fi

if ! command -v pacman >/dev/null 2>&1; then
	echo "pacman-target: pacman is not installed on the live system" >&2
	exit 1
fi

echo "pacman-target: installing into $root: $pkgs"

# --overwrite '*' because the target already holds files from the same build;
# this step only adds packages, it does not replace the base system.
# shellcheck disable=SC2086
pacman --root "$root" \
	--dbpath "$root/var/lib/pacman" \
	--cachedir "$root/var/cache/pacman/pkg" \
	--logfile "$root/var/log/pacman.log" \
	--config /etc/pacman.conf \
	--arch x86_64 \
	-S --needed --noconfirm --overwrite '*' $pkgs

# Refresh the target's linker cache for the new libraries.
if [ -x "$root/sbin/ldconfig" ]; then
	"$root/sbin/ldconfig" -r "$root" || true
elif [ -x "$root/usr/sbin/ldconfig" ]; then
	"$root/usr/sbin/ldconfig" -r "$root" || true
fi

echo "pacman-target: done"
