# Chapter 3: Package Management with pacman

## How the local repository works

The base system installs pacman with one repository of its own:

```text
/srv/pacman/repos/lfs/      the package files and the database
/srv/pacman/source/lfs/     a copy of every PKGBUILD that built them
/etc/pacman.conf            [lfs] Server = file:///srv/pacman/repos/lfs
```

`blfs-scripts` adds to the same repository. Every group build ends with three
steps inside the target: build the package, add it to the database, install it.

## mkpkg

`mkpkg` is the one-command wrapper the LFS (w/Pacman) book uses. The driver
calls it for every package:

```sh
mkpkg /sources/blfs-ports/glib
```

It does five things:

1. creates the unprivileged `pacman` user if it is missing,
2. copies the port into `/sources/` and gives it to `root:pacman`,
3. runs `makepkg` as that user, so no build runs as root,
4. copies the `.pkg.tar.zst` into the repository and runs `repo-add`,
5. installs it with `pacman -S --noconfirm`, then keeps the PKGBUILD in
   `/srv/pacman/source/lfs`.

A failed build stops before step 3 finishes, so a half-installed package cannot
happen: `makepkg` writes the package file only after `package()` returns 0.

## Anatomy of a PKGBUILD

The generated recipes share this shape:

```sh
pkgname=glib
pkgver=2.90.2
pkgrel=1
pkgdesc="GLib utility library"
arch=('x86_64')
url="https://download.gnome.org/sources/glib/2.90/glib-2.90.2.tar.xz"
license=('GPL')
depends=('libffi')
makedepends=('gcc' 'make' 'pkgconf' 'meson' 'ninja' 'cmake' 'gettext')
options=('!strip')
source=('https://download.gnome.org/sources/glib/2.90/glib-2.90.2.tar.xz')
sha256sums=('edf473b4...')

build() {
    meson setup build --prefix=/usr ... $opts
    ninja -C build
}

package() {
    DESTDIR="$pkgdir" ninja -C build install
}
```

Four fields matter more than the rest:

| Field | Why it matters here |
|---|---|
| `depends` | pacman installs these first and refuses the install if one is missing |
| `options=('!strip')` | keeps symbols and prebuilt binaries usable |
| `sha256sums` | a mismatch stops the build before anything runs |
| `package()` | the files that end up owned by the package |

`depends` is not documentation. It is the list the driver sorts by
([Chapter 4](04-manifests-and-ports.md)) and the list pacman checks at install
time.

## Rebuild rules

| Change | What to do |
|---|---|
| manifest row (version, hash, flags) | `./blfs.sh ports`, then the group with `FORCE=1` |
| a PKGBUILD in `pkgs/` | the group again; the port is copied on every build |
| a dependency added to a row | `./blfs.sh ports`, then `./blfs.sh deps` |
| a package already installed, rebuilt | `sudo pacman -U /srv/pacman/repos/lfs/<file>.pkg.tar.zst` inside the target |

`FORCE=1` reruns steps that are already `ok`. Without it, a group build skips
them:

```sh
sudo FORCE=1 ./blfs.sh x11
```

## Removing a package

```sh
chroot /mnt/lfs pacman -R glib
chroot /mnt/lfs pacman -Ql glib      # files it owned
chroot /mnt/lfs pacman -Qo /usr/lib/libglib-2.0.so.0
```

pacman refuses to remove a package another one depends on. Use `-Rdd` only when
you know why the dependency is not real; the usual cause is a `depends` entry
that names a package the base already provides.

## A note on duplicate files

Two packages that ship the same path make pacman stop with
`exists in filesystem`. It is the most common failure in a tree like this, and
it is always correct: a second owner means one of the two recipes is wrong. The
usual cases:

* a library built twice because a row repeats something the base has (`zlib`,
  `libffi`, `openssl`, `sqlite`),
* a `make install` that writes a config file another package owns,
* an old hand `make install` left files behind before the package existed.

`pacman -Qo <path>` answers the question; fix the recipe, not the database.
