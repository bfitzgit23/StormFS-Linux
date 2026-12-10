#!/bin/sh -e
# rust-bin - the compiler and Cargo from the official x86_64 toolchain.
#
# Hand-written, because Rust cannot bootstrap itself from source alone:
# building rustc needs a working rustc of the previous release.  Upstream ships
# that toolchain as one installable tarball, so this recipe installs it instead
# of running a multi-hour source build whose only purpose would be to replace
# itself.  The SLFS Rust packages (eza, fd, ripgrep, helix, typst, jaq, tealdeer,
# alacritty) build with the rustc and cargo this package installs.
#
# The tarball holds an install.sh that honours DESTDIR, so nothing is written
# outside the staging tree.  --disable-ldconfig is passed because the package
# must not touch the target's loader configuration; the postinst below runs
# ldconfig once, after dpkg has unpacked the shared libraries.
#
# Cargo keeps its registry in ~/.cargo by default; /etc/profile.d/rust.sh points
# every user at /usr/lib/cargo so the crate cache is shared.  Crates are fetched
# at build time, so the build host needs network access.
#
# glibc and gcc-libs are base packages from lfs-scripts, not .debs, so they are
# not in Depends.  Version and checksum come from
# https://static.rust-lang.org/dist/channel-rust-stable.toml (pkg.rust, target
# x86_64-unknown-linux-gnu); bump both together.

pkgname=rust-bin
pkgver=1.100.1
arch=amd64
section=devel
pkgdesc="Rust compiler, Cargo and the standard library (official toolchain)"
url="https://static.rust-lang.org/dist/2026-11-27/rust-1.100.1-x86_64-unknown-linux-gnu.tar.xz"
sha256=cf0d1dc00dbccc0bc63ec0bdb3da8bafe3e969cb3fbfa36dc5e6205467a50fea
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

(cd "$_src" && DESTDIR="$stage" ./install.sh --prefix=/usr --disable-ldconfig)
[ -x "$stage/usr/bin/rustc" ] || deb_die "the Rust tarball installed no rustc"

install -d "$stage/usr/lib/cargo" "$stage/etc/profile.d"
cat > "$stage/etc/profile.d/rust.sh" <<'EOS'
# Rust: the toolchain lives in /usr; keep the crate cache system-wide.
export CARGO_HOME=${CARGO_HOME:-/usr/lib/cargo}
EOS
chmod 0644 "$stage/etc/profile.d/rust.sh"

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
