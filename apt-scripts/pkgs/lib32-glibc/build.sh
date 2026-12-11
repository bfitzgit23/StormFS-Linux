#!/bin/sh -e
# lib32-glibc - the 32-bit C library and dynamic loader for multilib.
#
# Hand-written, because it is a second configure pass of the same glibc the
# base was built with, with a different host triple, a different libdir and a
# custom loader path.  A generated port cannot express that.
#
# It needs a gcc built with --enable-multilib --with-multilib-list=m32,m64.
# The LFS base gcc is built with --disable-multilib by default; build it with
# LFS_MULTILIB=1 (see lfs-scripts/pkgs/gcc/PKGBUILD) and check with:
#
#     echo 'int main(void){return 0;}' > /tmp/t.c && gcc -m32 /tmp/t.c -o /tmp/t && /tmp/t
#
# The version and the hash match lfs-scripts/pkgs/glibc exactly: both halves
# come from one tarball.

pkgname=lib32-glibc
pkgver=2.44
arch=i386
section=libs
pkgdesc="32-bit GNU C library and dynamic loader in /usr/lib32 (multilib)"
url="https://mirror.csclub.uwaterloo.ca/gnu/glibc/glibc-2.44.tar.xz"
sha256=37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667
# glibc itself is a base package from lfs-scripts and has no .deb, so a
# Depends on it would make apt refuse the install.  It is a comment instead.
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

# --- 32-bit pass -----------------------------------------------------------
cd "$_src"
mkdir -p build32
cd build32
CC="gcc -m32" CXX="g++ -m32" ../configure \
	--host=i686-pc-linux-gnu \
	--build=x86_64-pc-linux-gnu \
	--prefix=/usr \
	--libdir=/usr/lib32 \
	--disable-werror \
	--disable-nscd \
	--enable-kernel=5.4 \
	--enable-stack-protector=strong \
	libc_cv_slibdir=/usr/lib32 \
	libc_cv_rtlddir=/usr/lib32
make

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage"
make DESTDIR="$stage" install

# Keep only what a 32-bit runtime needs.  Everything else would overwrite or
# shadow 64-bit files (/usr/bin/ldconfig, /usr/share/locale, headers).
rm -rf "$stage/usr/bin" "$stage/usr/sbin" "$stage/usr/share" \
       "$stage/usr/include" "$stage/usr/lib32/pkgconfig" \
       "$stage/usr/lib32/audit" "$stage/usr/lib32/bin" "$stage/etc"
rm -rf "$stage"/usr/lib32/*.a

# The loader must exist at the path 32-bit binaries record.
if [ ! -e "$stage/usr/lib32/ld-linux.so.2" ]; then
	_ld=$(ls -1 "$stage"/usr/lib32/ld-*.so | head -n1)
	ln -sf "$(basename "$_ld")" "$stage/usr/lib32/ld-linux.so.2"
fi

# Let the 64-bit ldconfig see the 32-bit directory.
install -d "$stage/etc/ld.so.conf.d"
printf '/usr/lib32\n' > "$stage/etc/ld.so.conf.d/lib32.conf"

# One ldconfig run after install, so the 32-bit libraries are in the cache.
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
