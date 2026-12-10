#!/bin/sh -e
# oh-my-bash - themes, plugins and aliases for bash.
#
# Hand-written, because there is nothing to compile and the package touches one
# file outside its own tree: the install script adds a source line to
# /etc/skel/.bashrc, so new users get the framework without doing anything.
# A generated port would only copy files, and the framework would stay off.
#
# Upstream has no tagged releases, so the recipe pins one commit.  Bump pkgver
# and the URL commit together: a floating branch would make two builds of the
# same pkgrel differ.
#
# Nothing is enabled by default.  oh-my-bash changes the prompt and the shell
# options, so postinst only adds it to /etc/skel/.bashrc and prints the two
# lines an existing user should add.  postrm removes the block again.
#
# bash comes from the LFS base, not from a .deb, so it is not in Depends.  git,
# fzf and thefuck are optional: they only change what the prompt can show.

pkgname=oh-my-bash
pkgver=94c2977
arch=all
section=shells
pkgdesc="Bash configuration framework: themes, plugins and aliases"
url="https://github.com/ohmybash/oh-my-bash/archive/94c2977eda06f230aafa9628fcd869123f01896b.tar.gz"
sha256=2d50a7eb5573d3611e9fe46e4c56b27e230cb6941c8fe88f695d71bfefaffff9
depends=""
confs=""
patches=""

. /sources/apt-build/deb.sh

deb_fetch "$url" "$sha256"
_src=$(deb_unpack)

stage=$BASE/pkg
rm -rf "$stage"
mkdir -p "$stage/usr/share/oh-my-bash"

cp -a "$_src/." "$stage/usr/share/oh-my-bash/"
rm -rf "$stage/usr/share/oh-my-bash/.git" \
       "$stage/usr/share/oh-my-bash/.github"
[ -f "$stage/usr/share/oh-my-bash/oh-my-bash.sh" ] ||
	deb_die "the tarball has no oh-my-bash.sh"

install -d "$stage/usr/share/licenses/$pkgname"
for f in "$_src"/LICENSE.md "$_src"/LICENSE; do
	[ -f "$f" ] || continue
	install -m644 "$f" "$stage/usr/share/licenses/$pkgname/"
done

# The framework reads these paths when OSH is set, so make the default explicit
# instead of relying on the user's home directory.
install -d "$stage/etc/profile.d"
cat > "$stage/etc/profile.d/oh-my-bash.sh" <<'EOS'
# oh-my-bash lives here. Interactive bash reads it from ~/.bashrc.
export OSH=/usr/share/oh-my-bash
EOS
chmod 0644 "$stage/etc/profile.d/oh-my-bash.sh"

# --- postinst: add the source line to /etc/skel/.bashrc --------------------
mkdir -p "$stage/DEBIAN"
cat > "$stage/DEBIAN/postinst" <<'EOS'
#!/bin/sh
set -e

SKEL=/etc/skel/.bashrc
MARK="# oh-my-bash"

_add_to_skel() {
	[ -f "$SKEL" ] || : > "$SKEL"
	grep -qF "$MARK" "$SKEL" 2>/dev/null && return 0
	cat >> "$SKEL" <<'EOF'

# oh-my-bash
export OSH=/usr/share/oh-my-bash
[ -f "$OSH/oh-my-bash.sh" ] && . "$OSH/oh-my-bash.sh"
EOF
}

_add_to_skel
cat <<'EOF'
oh-my-bash: installed in /usr/share/oh-my-bash.
            New users get it from /etc/skel/.bashrc.
            For the current user, add these lines to ~/.bashrc:
                export OSH=/usr/share/oh-my-bash
                [ -f "$OSH/oh-my-bash.sh" ] && . "$OSH/oh-my-bash.sh"
            Themes and plugins: ~/.bashrc sets OSH_THEME and plugins=(...).
EOF
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postinst"

# --- postrm: take the block out of /etc/skel/.bashrc -----------------------
# The pacman recipe removed the marker line only and left the two lines below
# it behind.  This removes the whole block, and only when the lines are the ones
# postinst wrote.
cat > "$stage/DEBIAN/postrm" <<'EOS'
#!/bin/sh
set -e

SKEL=/etc/skel/.bashrc
MARK="# oh-my-bash"

[ -f "$SKEL" ] || exit 0
if ! grep -qF "$MARK" "$SKEL" 2>/dev/null; then
	exit 0
fi

awk -v mark="$MARK" '
	$0 == mark { skip = 2; next }
	skip > 0 && ($0 == "export OSH=/usr/share/oh-my-bash" ||
	             $0 ~ /oh-my-bash[.]sh/) { skip--; next }
	{ skip = 0; print }
' "$SKEL" > "$SKEL.tmp" && mv "$SKEL.tmp" "$SKEL"
exit 0
EOS
chmod 0755 "$stage/DEBIAN/postrm"

deb_pack "$stage"
deb_index
deb_install_deb
deb_msg "installed $pkgname $pkgver"
