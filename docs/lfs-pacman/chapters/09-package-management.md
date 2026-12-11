# Chapter 9: Package Management with pacman

The stock LFS book installs every package with `make install`. The files land
on disk, and nothing records that they came from a package: `pacman -Q` cannot
list them, `pacman -R` cannot remove them, and no tool says which package owns
`/usr/bin/sed`.

This book installs chapter 8 and chapter 9 the way the pacman edition of the
book does. Each package is a PKGBUILD. `makepkg` builds the same tarball with
the same configure options, writes a `.pkg.tar.xz`, the package goes into a
local repository, and `pacman` installs it. The build is the book's build; only
the bookkeeping changes.

## The three pieces

| Piece | File | Job |
|---|---|---|
| the builder | `lfs-scripts/files/mkpkg` | build one PKGBUILD, add it to the repository, install it |
| the settings | `lfs-scripts/files/makepkg.conf` | architecture, compiler flags, package format |
| the repositories | `lfs-scripts/files/pacman.conf` | the `[lfs]` repository and its trust level |

`bootstrap.sh` stage 2 copies `steps/`, `pkgs/` and `files/` into
`$LFS/sources/lfs-scripts/` and installs `mkpkg` as `/usr/bin/mkpkg` inside the
new system. After that the whole install runs in the chroot:

```sh
# mkpkg /sources/lfs-scripts/pkgs/<name>
```

## What mkpkg does

Read `files/mkpkg` once before you run it. It is short, and every step matters.

### 1. The build user

```sh
id pacman >/dev/null 2>&1 || \
        useradd -r -m -d /home/pacman -s /bin/bash -g users pacman
```

`makepkg` refuses to run as root, and that refusal is a feature: a PKGBUILD is
a shell script, and a shell script from the network should not build as root.
The user `pacman` is a system account with a home directory and no password.

### 2. A clean build tree

```sh
rm -rf "$build"
mkdir -p "$build"
cp -a "$dir/." "$build/"
```

The PKGBUILD directory is copied into `/sources/<name>` for every build, so a
failed build never leaves half a source tree behind for the next one.

Two files are copied next to the PKGBUILD when it names them, because the
`pacman` PKGBUILD lists `/etc/pacman.conf` and `/etc/makepkg.conf` as sources:

```sh
for f in pacman.conf makepkg.conf; do
        ...
        cp -f "/sources/lfs-scripts/files/$f" "$build/$f"
done
```

### 3. Ownership

```sh
chown -R root:pacman "$build"
chmod 2775 "$build"
chmod 664 "$build/PKGBUILD"
```

The directory is group-writable with the set-group-ID bit, so every file the
build user creates stays in the `pacman` group. The PKGBUILD itself is
read-only for the build user.

### 4. makepkg

```sh
su pacman -s /bin/sh -c "cd $build && makepkg -L --nodeps --holdver -f $*"
```

* `-L` writes a build log next to the package.
* `--nodeps` skips dependency installation: chapter 8 builds in the order the
  book gives, and `pacman` cannot install a package before it exists.
* `--holdver` keeps the version that the PKGBUILD names; makepkg does not go
  looking for a newer one.
* `-f` overwrites a package that is already in the build directory.

### 5. The local repository

```sh
cp -v "$pkgfile" "$REPO/"
repo-add "$DB" "$REPO/$(basename "$pkgfile")"
```

`$REPO` is `/srv/pacman/repos/lfs` and `$DB` is `lfs.db.tar.xz`. `repo-add`
adds the package to the database and writes the index that `pacman` reads. No
server, no signing: the repository is a directory on the same disk.

### 6. Install

```sh
pacman -Syu --noconfirm
pacman -S "$name" --overwrite '*' -dd --noconfirm
```

`-Syu` refreshes the databases, so the new package is visible. `-dd` skips the
dependency and version checks: chapter 8 is a first install, and the packages
already on disk were installed the same way. `--overwrite '*'` lets a package
replace a file that an earlier package shipped, which is how the book's
bootstrap packages work.

The PKGBUILD is then copied to `/srv/pacman/source/lfs/<name>`, so the recipe
that built a package stays with the system.

## makepkg.conf

`files/makepkg.conf` is the book's copy. Five settings do most of the work:

```ini
CARCH="x86_64"
CHOST="x86_64-pc-linux-gnu"
INTEGRITY_CHECK=(sha256)
PKGEXT='.pkg.tar.xz'
SRCDEST=/sources
```

The first four are the book's. `SRCDEST` is the one addition: the driver has
already downloaded every tarball into `/sources`, so `makepkg` reads it there
instead of downloading it again into the build tree.

`CFLAGS` carries the hardening flags the book uses: `-O2 -pipe -fno-plt`,
`-D_FORTIFY_SOURCE=3`, `-fstack-clash-protection`, `-fcf-protection` and
`-fno-omit-frame-pointer`. `LDFLAGS` adds `relro`, `now` and
`pack-relative-relocs`. A package that fails because of a flag fails at
compile time with a message that names the flag.

`BUILDENV=(!distcc color !ccache check !sign)` runs the `check()` function
when a PKGBUILD has one. glibc's `check()` tolerates 12 known failures and
stops above that.

## pacman.conf

The only active repository is local:

```ini
[lfs]
SigLevel = Optional TrustAll
Server = file:///srv/pacman/repos/lfs
```

`TrustAll` is correct here: the packages were built on this machine, minutes
ago. A repository that other machines use needs a keyring and a signature; see
`pacman-key` if you get that far.

`HoldPkg = pacman glibc` stops a `pacman -R` from removing the two packages
that everything else needs.

## Using pacman

```sh
# list every installed package
pacman -Q

# files of one package
pacman -Ql glibc | head

# which package owns a file
pacman -Qo /usr/bin/sed

# details of one package
pacman -Qi pacman

# remove a package
pacman -R less

# remove a package and the packages that need it
pacman -Rs less

# search the local repository
pacman -Ss gcc
```

`pacman -Qkk <name>` checks the files of an installed package against its
database entry. On this system it reports modified files, because install
scripts and configuration change them after install; read the output, do not
panic at it.

## Why the build user is not root

A PKGBUILD runs `prepare()`, `build()` and `package()` as ordinary shell code.
A wrong `rm -rf` in a `prepare()` function deletes whatever the user running it
can delete. As `pacman`, that is `/sources/<name>` and not `/usr`. The only
root step is the install, and `pacman` does that with the file list that
`makepkg` wrote, not with a shell command from the recipe.

## What this chapter assumes

The chapter 8 build has already installed `fakeroot`, because `makepkg` uses it
to record file ownership without being root. `pacman` and `pacman-contrib` are
the last two packages of chapter 8, and the build uses `mkpkg` for all of them,
so the toolchain and the package manager are both present when chapter 9
starts.

## Check the result

```sh
pacman -Q | wc -l
pacman -Qo /usr/bin/bash
ls /srv/pacman/repos/lfs | head
```

The first command prints the number of installed packages, the second names
`bash`, and the third shows the repository: one `.pkg.tar.xz` per package plus
`lfs.db.tar.xz` and its links.

> **Status:** the recipes and `mkpkg` were checked with `bash -n` and `sh -n`.
> No package has been built on the machine that wrote this book, so the
> commands above are the plan, not a transcript.
