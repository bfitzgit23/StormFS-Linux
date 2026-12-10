# Chapter 11: pacman and apt Side by Side

## The two trees

| | `blfs-scripts` | `apt-scripts` |
|---|---|---|
| recipe | `pkgs/<name>/PKGBUILD` or generated | `pkgs/<name>/build.sh` or generated |
| build tool | `makepkg` as the `pacman` user | plain `make`/`ninja` as root in the chroot |
| package | `.pkg.tar.zst` | `.deb` |
| repository | `/srv/pacman/repos/lfs` | `/srv/apt/repo` |
| index | `lfs.db.tar.xz` via `repo-add` | `Packages` via `dpkg-scanpackages` |
| install | `pacman -S <name>` | `apt-get install <name>` |
| remove | `pacman -R <name>` | `apt-get remove <name>` |
| file owner | `pacman -Qo <path>` | `dpkg -S <path>` |
| list files | `pacman -Ql <name>` | `dpkg -L <name>` |
| verify files | `pacman -Qkk <name>` | `dpkg -V <name>` |
| state | `state/build.state` | `state/build.state` |
| 32-bit name | `lib32-glib` | `lib32-glib` |
| 32-bit files | `/usr/lib32` | `/usr/lib32` |
| groups | 9 | 10 |
| packages | 293 generated + 27 recipes | 293 generated + 29 recipes |

## What is shared

The package tables. `x11.conf`, `xfce.conf`, `slfs.conf` and `lib32.conf` live in
`blfs-scripts/manifest` and are read by both drivers. A version, a URL, a
sha256, a dependency and a configure line have exactly one home.

That is a deliberate choice, and it has one rule: change a version in the table,
never in a generated file. Both drivers regenerate from the table.

## What is not shared

* **The group list.** The apt tree adds `pm` in front of the pacman order, so
dpkg and apt build before anything they install. The other nine groups are the
same, with the same packages.
* **The recipe format.** A PKGBUILD is a bash script with metadata functions; a
  `build.sh` is a POSIX shell script with variables and a shared helper.
* **The install flow.** `mkpkg` builds as an unprivileged user and adds to the
  repository; `deb.sh` builds as root in the chroot and packs straight into it.
* **The 32-bit naming model.** Both keep `lib32-` names, but dpkg needs an
  `Architecture: i386` field and Debian would normally use multiarch instead.

## Do not mix them

Both trees install to the same paths and neither knows about the other's
database. A file owned by a pacman package and a dpkg package at once is a file
two packagers will fight over:

```sh
# wrong: both databases claim /usr/lib/libglib-2.0.so.0
pacman -S glib
apt-get install glib
```

Pick one for a system. The installer ISO and the Calamares preset assume
pacman; a system installed from that ISO must not get apt packages on top
unless you know that dpkg will not see the pacman files as its own.

## Moving a package between the trees

A recipe converts in one direction with little work:

| Direction | Work |
|---|---|
| PKGBUILD -> `build.sh` | copy the configure line to `confs`, the `make install` to the install step, the `depends` to the field |
| table row -> `build.sh` | automatic: `./apt.sh ports` |
| `build.sh` -> PKGBUILD | copy the metadata and the install step; `package()` takes `$pkgdir` instead of `$DESTDIR` |

The three hand-written apt recipes exist because the first direction needed
more than a copy: dpkg has configure switches pacman does not care about (the
start-stop-daemon conflict), apt has cmake feature choices, and glibc needs a
second pass.

## Which one to choose

* **pacman** if you want the full tree today: the installer, browsers, office,
  Wine, Qt6, Calamares and the ISO all work from PKGBUILDs.
* **apt** if you want apt on the system, or if you are building a base for
  something that expects `.deb` packages. Expect to write the missing recipes.

Both give the same result on disk for the packages they share. The desktop is
identical; only the bookkeeping differs.
