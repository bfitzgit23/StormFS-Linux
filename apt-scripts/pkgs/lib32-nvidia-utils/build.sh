#!/bin/sh -e
# lib32-nvidia-utils - the 32-bit NVIDIA libraries for multilib.
#
# Hand-written, because the pieces come from the 32/ directory of the same
# self-extracting .run file that the "nvidia" package uses.  deb_unpack knows
# tar and zip only, so the archive is run with --extract-only both times.
#
# These are the OpenGL/EGL/CUDA vendor libraries for 32-bit programs (Steam,
# older games, Wine with 32-bit prefixes).  They need a 32-bit loader, which
# comes from lib32-glibc, so this package is useful only on a multilib system
# built with MULTILIB=1.
#
# No kernel module is built here: the 64-bit nvidia package owns that.
#
# Needs in the target: zstd (the payload is zstd) and binutils (readelf).
#
# Not verified: nothing here was built.

pkgname=lib32-nvidia-utils
pkgver=620.85.02
arch=i386
section=libs
pkgdesc="32-bit NVIDIA user-space libraries (GL, EGL, CUDA) for multilib"
url="https://download.nvidia.com/XFree86/Linux-x86_64/620.85.02/NVIDIA-Linux-x86_64-620.85.02.run"
sha256=7e4d8a1e690ca3d4b9bd5650d19450b864ef970eb4d0a8b3a74dfcb84395e534
depends="nvidia lib32-glibc"
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"

# The same archive as the nvidia package; the cache keeps one copy.
_src=$BASE/src/NVIDIA-Linux-x86_64-$pkgver
rm -rf "$BASE/src"
mkdir -p "$BASE/src"
(cd "$BASE/src" && sh "$CACHE/NVIDIA-Linux-x86_64-$pkgver.run" --extract-only) ||
	deb_die "the .run file did not extract; is zstd installed in the target?"
[ -d "$_src/32" ] ||
	deb_die "this .run has no 32-bit libraries (32/): $pkgver ships 64-bit only"

deb_msg "32-bit libraries from $_src/32"

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
install -d "$stage/usr/lib32"

for f in "$_src"/32/lib*.so.*; do
	if [ -f "$f" ]; then install -m755 "$f" "$stage/usr/lib32/"; fi
done
ls "$stage/usr/lib32/"lib*.so.* >/dev/null 2>&1 ||
	deb_die "the 32/ directory holds no lib*.so* files"

# Same SONAME rule as the 64-bit package: link what the loader asks for.
for f in "$stage"/usr/lib32/lib*.so.*; do
	[ -f "$f" ] || continue
	soname=$(readelf -d "$f" 2>/dev/null |
		sed -n 's/.*SONAME.*\[\(.*\)\]/\1/p' | head -n1)
	[ -n "$soname" ] || continue
	if [ "$soname" = "$(basename "$f")" ]; then continue; fi
	ln -sf "$(basename "$f")" "$stage/usr/lib32/$soname"
done
for name in libcuda libnvidia-ptxjitcompiler libnvidia-ml; do
	real=$(ls -1 "$stage/usr/lib32/$name.so".* 2>/dev/null | sort -V | tail -1) || true
	if [ -n "$real" ]; then ln -sf "$(basename "$real")" "$stage/usr/lib32/$name.so"; fi
done

# 32-bit glvnd vendor description.
install -d "$stage/usr/share/glvnd/egl_vendor.d"
cat > "$stage/usr/share/glvnd/egl_vendor.d/10_nvidia.json" <<'EOF'
{
    "file_format_version" : "1.0.0",
    "ICD" : {
        "library_path" : "libEGL_nvidia.so.0"
    }
}
EOF

# --- postinst: the 32-bit loader cache ------------------------------------
# lib32-glibc put /usr/lib32 in /etc/ld.so.conf.d, but a new library in that
# directory is invisible until the 64-bit ldconfig reads the file again.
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
