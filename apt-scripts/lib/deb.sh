#!/bin/sh
# deb.sh - build helper for one apt-scripts port.  Runs inside the target
# chroot, sourced by every generated build.sh.
#
# It does for dpkg what makepkg does for pacman: fetch the tarball, check the
# sha256, unpack, apply patches, build, install into a staging directory, write
# DEBIAN/control, pack the .deb, refresh the local repository index and install
# the package with apt-get.
#
# The calling script sets: pkgname pkgver url sha256 depends confs patches arch
# section pkgdesc.  Nothing here needs the network beyond the tarball and the
# patches the manifest names.

REPO=${APT_REPO:-/srv/apt/repo}
CACHE=${APT_CACHE:-/sources/apt-cache}
BASE=${APT_WORK:-/sources/apt-work}

deb_die() { echo "deb: $*" >&2; exit 1; }
deb_msg() { printf '-> %s\n' "$*"; }

# deb_fetch <url> <sha256|SKIP> - download into the cache, verify the hash
deb_fetch() {
	_url=$1; _sum=$2
	_file=$CACHE/$(basename "${_url%%\?*}")
	mkdir -p "$CACHE"
	if [ -f "$_file" ] && [ "$_sum" != SKIP ]; then
		if echo "$_sum  $_file" | sha256sum -c - >/dev/null 2>&1; then
			return 0
		fi
		deb_msg "cached $_file does not match its sha256; downloading again"
		rm -f "$_file"
	fi
	[ -f "$_file" ] && return 0
	deb_msg "fetch $(basename "$_file")"
	if command -v wget >/dev/null 2>&1; then
		wget -c --tries=3 --waitretry=5 --connect-timeout=30 --read-timeout=60 \
			-O "$_file.part" "$_url" || deb_die "download failed: $_url"
	elif command -v curl >/dev/null 2>&1; then
		curl -fL --retry 3 --connect-timeout 20 -o "$_file.part" "$_url" ||
			deb_die "download failed: $_url"
	else
		deb_die "need wget or curl in the target"
	fi
	mv "$_file.part" "$_file"
	if [ "$_sum" != SKIP ]; then
		echo "$_sum  $_file" | sha256sum -c - >/dev/null 2>&1 ||
			deb_die "sha256 mismatch: $_file"
	fi
}

# deb_unpack - extract the tarball and print the source directory
#
# The usual tarball has one top directory, and that directory is the source.
# Some have none: the broadcom-wl archive has Makefile, lib/ and src/ at its
# root, so its files land directly in $BASE/src and that path is the source
# directory.  The rule is the top-level directory count, so a tarball with
# several of them is also unpacked in place: there is no single one to pick.
deb_unpack() {
	_file=$CACHE/$(basename "${url%%\?*}")
	rm -rf "$BASE/src"
	mkdir -p "$BASE/src"
	case $_file in
		*.tar.xz|*.tar.gz|*.tar.bz2|*.tgz|*.tar) tar -xf "$_file" -C "$BASE/src" ;;
		*.tar.zst) tar --zstd -xf "$_file" -C "$BASE/src" ;;
		*.zip)     unzip -q "$_file" -d "$BASE/src" ;;
		*)         deb_die "unknown archive type: $_file" ;;
	esac
	# Count the directories at the top level.  Dotfiles are not matched by the
	# glob, so a .gitignore next to the source directory does not change this.
	_dirs=0
	_first=
	for _e in "$BASE/src"/*; do
		[ -d "$_e" ] || continue
		_dirs=$((_dirs + 1))
		_first=$_e
	done
	if [ "$_dirs" = 1 ]; then
		printf '%s\n' "$_first"
		return 0
	fi
	printf '%s\n' "$BASE/src"
}

# deb_patches <srcdir> - apply the "url,sha256" pairs from the manifest
deb_patches() {
	[ -n "$patches" ] || return 0
	cd "$1" || deb_die "no source directory $1"
	for _pair in $patches; do
		_purl=${_pair%,*}
		_psum=${_pair#*,}
		[ -n "$_purl" ] || continue
		deb_fetch "$_purl" "$_psum"
		deb_msg "patch $(basename "$_purl")"
		patch -Np1 -i "$CACHE/$(basename "$_purl")" ||
			deb_die "patch failed: $(basename "$_purl")"
	done
}

# deb_build <srcdir> - pick the build system the tree ships
deb_build() {
	cd "$1" || deb_die "no source directory $1"
	if [ -f Cargo.toml ] && [ ! -f meson.build ] && [ ! -f CMakeLists.txt ] &&
		[ ! -x configure ]; then
		deb_msg "cargo build"
		cargo build --release --locked $confs
		return 0
	fi
	if [ -f meson.build ] && [ ! -x configure ]; then
		deb_msg "meson build"
		meson setup build --prefix=/usr --sysconfdir=/etc \
			--localstatedir=/var --buildtype=release $confs
		ninja -C build
	elif [ -f CMakeLists.txt ] && [ ! -x configure ]; then
		deb_msg "cmake build"
		cmake -S . -B build -DCMAKE_INSTALL_PREFIX=/usr \
			-DCMAKE_BUILD_TYPE=Release $confs
		cmake --build build
	else
		deb_msg "configure build"
		./configure --prefix=/usr --sysconfdir=/etc \
			--localstatedir=/var $confs
		make
	fi
}

# deb_install <srcdir> <staging> - install into the staging directory
deb_install() {
	cd "$1" || deb_die "no source directory $1"
	if [ -f Cargo.toml ] && [ ! -d build ] && [ ! -x configure ]; then
		cargo install --path . --root "$2/usr" --locked --no-track --force
		return 0
	fi
	if [ -f build/build.ninja ]; then
		DESTDIR="$2" ninja -C build install
	elif [ -f build/Makefile ]; then
		DESTDIR="$2" cmake --install build
	else
		make DESTDIR="$2" install
	fi
}

# deb_pack <staging> - write DEBIAN/control and build the .deb
deb_pack() {
	_pkgdir=$1
	_args=$(printf '%s' "$depends" | tr ' ' ',')
	_inst=$(du -sk "$_pkgdir" | awk '{print $1}')
	mkdir -p "$_pkgdir/DEBIAN"
	{
		printf 'Package: %s\n' "$pkgname"
		printf 'Version: %s-1\n' "$pkgver"
		printf 'Architecture: %s\n' "${arch:-amd64}"
		printf 'Maintainer: StormFS <stormfs@localhost>\n'
		printf 'Installed-Size: %s\n' "${_inst:-0}"
		printf 'Section: %s\n' "${section:-misc}"
		printf 'Priority: optional\n'
		[ -n "$_args" ] && printf 'Depends: %s\n' "$_args"
		printf 'Description: %s\n' "$pkgdesc"
		printf ' Built by apt-scripts from a StormFS manifest row.\n'
	} > "$_pkgdir/DEBIAN/control"
	chmod 0644 "$_pkgdir/DEBIAN/control"

	mkdir -p "$REPO"
	deb_msg "pack ${pkgname}_${pkgver}-1_${arch:-amd64}.deb"
	dpkg-deb --root-owner-group --build "$_pkgdir" \
		"$REPO/${pkgname}_${pkgver}-1_${arch:-amd64}.deb" >/dev/null ||
		deb_die "dpkg-deb failed for $pkgname"
}

# deb_index - refresh Packages and Packages.gz in the local repository
deb_index() {
	cd "$REPO" || deb_die "no repository at $REPO"
	dpkg-scanpackages . /dev/null > Packages 2>/dev/null ||
		deb_die "dpkg-scanpackages failed in $REPO"
	gzip -9c Packages > Packages.gz
}

# deb_install_deb - install the package just built
deb_install_deb() {
	if ! apt-get -q update >/dev/null 2>&1; then
		deb_msg "apt-get update failed; run './apt.sh repo' and try again"
		return 1
	fi
	apt-get -q -y -o Dpkg::Options::=--force-confdef \
		-o Dpkg::Options::=--force-confold install "$pkgname" ||
		deb_die "apt-get install $pkgname failed"
}

deb_main() {
	[ -n "$pkgname" ] || deb_die "pkgname is empty"
	[ -n "$pkgver" ] || deb_die "pkgver is empty"
	[ -n "$url" ] || deb_die "url is empty"
	[ -n "$sha256" ] || deb_die "sha256 is empty"
	: "${arch:=amd64}" "${section:=misc}" "${depends:=}" "${confs:=}" "${patches:=}"

	deb_fetch "$url" "$sha256"
	_src=$(deb_unpack)
	deb_patches "$_src"
	deb_build "$_src"

	_stage=$BASE/pkg
	rm -rf "$_stage"
	mkdir -p "$_stage"
	deb_install "$_src" "$_stage"
	[ -n "$(ls -A "$_stage")" ] || deb_die "$pkgname installed no files"
	deb_pack "$_stage"
	deb_index
	deb_install_deb
	deb_msg "installed $pkgname $pkgver"
}
