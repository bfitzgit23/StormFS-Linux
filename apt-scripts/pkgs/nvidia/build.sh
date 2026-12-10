#!/bin/sh -e
# nvidia - the proprietary driver, user-space libraries plus open kernel
# modules, for the dpkg tree.
#
# Hand-written, because the source is a self-extracting archive and not a
# tarball, and because the kernel module must be built against one kernel
# source tree that the package itself cannot name.
#
# The .run file is Makeself with a zstd payload.  This recipe does NOT run
# nvidia-installer: that installer wants to edit distribution files, needs a
# "supported distribution", and refuses to work in a chroot without a loaded
# kernel module.  The archive is extracted and the pieces are placed by hand,
# so the result is the same on every host.
#
# The kernel module comes from kernel-open/, the open modules NVIDIA ships
# inside the same .run file.  The GL/EGL/CUDA libraries are the closed binaries
# from the same archive.  Both need one kernel source tree in the target: the
# newest /lib/modules/*/build.  uname -r is useless here, because the build runs
# in a chroot on the build host.
#
# Needs in the target: gcc, make, binutils, tar and zstd (the payload is zstd).
# glibc, bash, sed and grep are base packages, not debs, so Depends is empty.
# libglvnd is not in either manifest table, so /usr/share/glvnd and
# /usr/share/vulkan are placed for a libglvnd built by hand from BLFS.
#
# Not verified: nothing here was built.  This host has no kernel source tree
# under /lib/modules, no gcc and no /mnt/lfs.

pkgname=nvidia
pkgver=620.85.02
arch=amd64
section=libs
pkgdesc="NVIDIA proprietary driver: user-space libraries and open kernel modules"
url="https://download.nvidia.com/XFree86/Linux-x86_64/620.85.02/NVIDIA-Linux-x86_64-620.85.02.run"
sha256=7e4d8a1e690ca3d4b9bd5650d19450b864ef970eb4d0a8b3a74dfcb84395e534
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"

# deb_unpack knows tar and zip only; a .run file is a shell script with a
# payload, so run it instead.  --extract-only writes NVIDIA-Linux-x86_64-<ver>/
# in the current directory and installs nothing.
_src=$BASE/src/NVIDIA-Linux-x86_64-$pkgver
rm -rf "$BASE/src"
mkdir -p "$BASE/src"
(cd "$BASE/src" && sh "$CACHE/NVIDIA-Linux-x86_64-$pkgver.run" --extract-only) ||
	deb_die "the .run file did not extract; is zstd installed in the target?"
[ -d "$_src" ] || deb_die "no $_src after extraction"

# --- kernel modules --------------------------------------------------------
# One kernel tree, the newest that has a build/ directory.  A kernel without
# its source cannot load this driver, so stop before the long build.
_kver=""
_ksrc=""
for d in $(ls -1d /lib/modules/* 2>/dev/null | sort -V -r); do
	if [ -e "$d/build/Makefile" ]; then
		_kver=$(basename "$d")
		_ksrc=$d/build
		break
	fi
done
[ -n "$_kver" ] || deb_die "no /lib/modules/*/build tree: build the kernel and its source first"
deb_msg "kernel modules for $_kver from $_ksrc"

if ! make -C "$_ksrc" M="$_src/kernel-open" modules > "$BASE/src/modules-build.log" 2>&1; then
	tail -n 40 "$BASE/src/modules-build.log" >&2
	deb_die "the kernel module build failed; the log above says why"
fi

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"

# --- module files ----------------------------------------------------------
install -d "$stage/usr/lib/modules/$_kver/kernel/drivers/video/nvidia"
find "$_src/kernel-open" -name '*.ko' -exec install -m644 {} \
	"$stage/usr/lib/modules/$_kver/kernel/drivers/video/nvidia/" \;

# --- user-space libraries --------------------------------------------------
install -d "$stage/usr/lib"
for f in "$_src"/lib*.so.*; do
	if [ -f "$f" ]; then install -m755 "$f" "$stage/usr/lib/"; fi
done

# Link every SONAME the library declares.  The names on disk
# (libGLX_nvidia.so.620.85.02) are not what the dynamic loader asks for
# (libGLX_nvidia.so.0), and the numbers differ per library, so read the SONAME
# instead of guessing.
for f in "$stage"/usr/lib/lib*.so.*; do
	[ -f "$f" ] || continue
	soname=$(readelf -d "$f" 2>/dev/null |
		sed -n 's/.*SONAME.*\[\(.*\)\]/\1/p' | head -n1)
	[ -n "$soname" ] || continue
	if [ "$soname" = "$(basename "$f")" ]; then continue; fi
	ln -sf "$(basename "$f")" "$stage/usr/lib/$soname"
done
# Unversioned names for the CUDA toolkit and for software that links -lcuda.
for name in libcuda libnvidia-ptxjitcompiler libnvidia-fatbinaryloader \
	    libnvidia-ml libnvidia-allocator; do
	real=$(ls -1 "$stage/usr/lib/$name.so".* 2>/dev/null | sort -V | tail -1) || true
	if [ -n "$real" ]; then ln -sf "$(basename "$real")" "$stage/usr/lib/$name.so"; fi
done

# --- tools -----------------------------------------------------------------
install -d "$stage/usr/bin"
for t in nvidia-smi nvidia-debugdump nvidia-persistenced \
	 nvidia-cuda-mps-control nvidia-cuda-mps-server nvidia-modprobe; do
	if [ -f "$_src/$t" ]; then install -m755 "$_src/$t" "$stage/usr/bin/"; fi
done
if [ -f "$_src/nvidia-bug-report.sh" ]; then
	install -m755 "$_src/nvidia-bug-report.sh" "$stage/usr/bin/"
fi
for prof in "$_src"/nvidia-application-profiles-*.json; do
	if [ -f "$prof" ]; then
		install -Dm644 "$prof" "$stage/usr/share/nvidia/$(basename "$prof")"
	fi
done

# --- GSP firmware ----------------------------------------------------------
# Only newer boards load firmware from the filesystem; copy it when the archive
# carries it.
if [ -d "$_src/firmware" ]; then
	install -d "$stage/usr/lib/firmware/nvidia/$pkgver"
	cp -a "$_src"/firmware/. "$stage/usr/lib/firmware/nvidia/$pkgver/"
fi

# --- glvnd / Vulkan registration -------------------------------------------
install -d "$stage/usr/share/glvnd/egl_vendor.d" "$stage/usr/share/vulkan/icd.d"
cat > "$stage/usr/share/glvnd/egl_vendor.d/10_nvidia.json" <<'EOF'
{
    "file_format_version" : "1.0.0",
    "ICD" : {
        "library_path" : "libEGL_nvidia.so.0"
    }
}
EOF
if [ -f "$_src/nvidia_icd.json" ]; then
	install -m644 "$_src/nvidia_icd.json" "$stage/usr/share/vulkan/icd.d/nvidia_icd.json"
fi
if [ -f "$_src/nvidia_layers.json" ]; then
	install -Dm644 "$_src/nvidia_layers.json" \
		"$stage/usr/share/vulkan/implicit_layer.d/nvidia_layers.json"
fi

# --- module options --------------------------------------------------------
# modeset=1 gives a KMS console and is required for Wayland.  It is the driver
# default from 470 on; this file only makes it explicit and adds fbdev=1 so the
# framebuffer console stays on the card.
install -d "$stage/etc/modprobe.d"
cat > "$stage/etc/modprobe.d/nvidia.conf" <<'EOF'
options nvidia_drm modeset=1
options nvidia_drm fbdev=1
EOF
# The closed driver must win over Nouveau.
cat > "$stage/etc/modprobe.d/nvidia-blacklist-nouveau.conf" <<'EOF'
blacklist nouveau
options nouveau modeset=0
EOF

# --- postinst: module index, then the instructions -------------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

# The modules went to /usr/lib/modules/<kver>/kernel/drivers/video/nvidia, so
# every installed kernel needs a fresh module dependency file.
for d in /lib/modules/*; do
	[ -d "$d" ] || continue
	depmod -a "$(basename "$d")" 2>/dev/null || true
done

cat <<'EOF'
nvidia: modules installed for every kernel in /lib/modules.
        Load them now with:   modprobe nvidia_drm
        At boot, add these to /etc/rc.d/rc.modules (LFS bootscripts):
            /sbin/modprobe nvidia
            /sbin/modprobe nvidia_modeset
            /sbin/modprobe nvidia_drm
        With 32-bit software, also install lib32-nvidia-utils.
EOF
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

# --- postrm: the index must lose the files it names -----------------------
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
