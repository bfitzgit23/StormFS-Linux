# Chapter 4: Manifests and Generated Ports

## One line per package

Most packages in this tree are not written by hand. One line in a manifest file
describes one tarball:

```text
name|version|source-url|sha256|depends|description|configure-options|build-env|patches
```

| Field | Example | Notes |
|---|---|---|
| `name` | `xfce4-panel` | also the package name |
| `version` | `4.20.8` | becomes `pkgver` |
| `source-url` | `https://archive.xfce.org/src/xfce/xfce4-panel/4.20/xfce4-panel-4.20.8.tar.bz2` | the tarball, not the page |
| `sha256` | `a1b2...` | of that tarball |
| `depends` | `exo garcon libxfce4ui` | space separated, may be empty |
| `description` | `XFCE panel` | becomes `pkgdesc` |
| `configure-options` | `--disable-static` | appended to the configure line |
| `build-env` | `CFLAGS="-m32 -O2"` | exported before the build |
| `patches` | `https://.../fix.patch,sha256` | `url,sha256` pairs, applied with `-Np1` |

```sh
$ ./blfs.sh ports
generated 63 port(s) from x11.conf
generated 68 port(s) from xfce.conf
generated 140 port(s) from slfs.conf
generated 20 port(s) from lib32.conf
ok every dependency is built in this group or an earlier one
```

The output lands in `work/ports/<name>/PKGBUILD`. A file is rewritten only when
its content changes, so `makepkg`'s checksum cache stays valid.

## One template, many build systems

The generated PKGBUILD does not trust the table for the build system. It looks
at the unpacked tree:

| Tree has | Build |
|---|---|
| `meson.build` and no `configure` | `meson setup` + `ninja` |
| `CMakeLists.txt` and no `configure` | `cmake` + `cmake --build` |
| `Cargo.toml` and nothing else | `cargo build --release --locked` |
| anything else | `./configure` + `make` |

That is what lets one template cover the whole XFCE tree, where 4.20 uses
autotools and 4.21 uses meson. The install step follows the same rule.

## Dependencies are used, not just documented

`group_members` sorts every manifest by the `depends` column before it builds
anything. A row added in the wrong place still builds after what it needs.

The rule for the table itself: a dependency that the manifest does not list is
taken as provided by the base system or by an earlier group. That keeps the rows
short, and it keeps pacman from refusing an install over a package that is
already there.

A cycle does not stop the build. The rest keeps file order and a warning names
the file. Fix the cycle; a cyclic dependency is almost always a wrong row.

## Cross-group check

`./blfs.sh deps` answers one question: does any package need something a later
group builds? If it does, the install fails late, in the middle of a group,
which is the worst place to find out.

```sh
$ ./blfs.sh deps
warn lib32-glib (group multilib) needs lib32-pcre2, which group x11 builds later
```

`./blfs.sh deps <group>` prints the resolved build order for one group:

```sh
$ ./blfs.sh deps multilib
lib32-glibc
lib32-zlib
lib32-libpng
lib32-expat
lib32-libffi
lib32-pcre2
lib32-glib
...
```

## The group table

`manifest/blfs.conf` has three columns:

```text
group|package-or-manifest|where
```

`where` is `pkgs` for a hand-written recipe in `pkgs/<name>/PKGBUILD`, or
`manifest:<file>` for a whole table. The group order is the order `blfs.sh all`
uses:

```text
kernel drivers x11 multilib desktop extras qt6 slfs installer
```

A group may use what an earlier group installed. Adding a package is one line;
never move a line inside a group, because that is the build order.

## Adding a package

**A package with a normal tarball.** Add one row to the right manifest, run
`./blfs.sh ports`, then the group. If its tarball has no `configure`, no
`CMakeLists.txt` and no `meson.build`, it needs a hand-written recipe.

**A prebuilt binary or a vendor bundle.** Write `pkgs/<name>/PKGBUILD`, then add
`<group>|<name>|pkgs` to `manifest/blfs.conf`. Rules for those recipes:

* `options=('!strip')`, or the vendor binary loses its symbols and often breaks;
* no `sudo` inside the recipe: builds run as the unprivileged `pacman` user;
* no systemd units; ship a SysVinit script instead;
* a pinned `sha256sums`, or `SKIP` with a comment when upstream publishes none;
* `package()` never touches the network.

**A package the book builds with a patch.** Put the patch in the ninth field as
`url,sha256`. `ports.sh` writes it into `source=()`, checks the hash and applies
it with `patch -Np1` in `prepare()`.

## Where the numbers come from

Versions are the newest stable release of each package, or the version the BLFS
book pins when a patch depends on it. Every URL answered when the row was
written, and every sha256 was computed from the downloaded file. When you bump a
version, bump the hash in the same edit; a mismatch stops the build at the
validity check, before anything is compiled.
