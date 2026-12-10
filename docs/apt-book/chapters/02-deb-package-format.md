# Chapter 2: The Debian Package Format

## What a .deb is

A `.deb` is an `ar` archive with three members:

```text
debian-binary      the format version: "2.0\n"
control.tar.*      DEBIAN/control, postinst, preinst, prerm, postrm, conffiles
data.tar.*         the files, with the paths they take on the target
```

You can unpack one by hand:

```sh
ar t firefox-bin_162.0-1_amd64.deb
ar x firefox-bin_162.0-1_amd64.deb control.tar.xz
tar -xf control.tar.xz -C /tmp/ctl
cat /tmp/ctl/control
```

That is worth doing once: every failure in this chapter ends as a question
about one of those files.

## The control file this tree writes

`lib/deb.sh` writes one control file per package:

```text
Package: glib
Version: 2.90.2-1
Architecture: amd64
Maintainer: StormFS <stormfs@localhost>
Installed-Size: 8123
Section: misc
Priority: optional
Depends: libffi
Description: GLib utility library
 Built by apt-scripts from a StormFS manifest row.
```

| Field | Where it comes from | Notes |
|---|---|---|
| `Package` | the manifest `name` | lowercase, no spaces |
| `Version` | the manifest `version` plus `-1` | `-1` is the package revision; bump it when you rebuild the same upstream version |
| `Architecture` | `amd64`, or `i386` for `lib32-*` | one word; `all` for data-only packages |
| `Installed-Size` | `du -sk` of the staging tree | kilobytes; apt uses it for the disk estimate |
| `Depends` | the manifest `depends` field | see below |
| `Description` | the manifest `description` | the first line is the short description; a leading space makes a long line |

## The Description field

dpkg is strict here. The first line is the synopsis, and every following line
of the long description must start with exactly one space:

```text
Description: GLib utility library
 Built by apt-scripts from a StormFS manifest row.
```

A line without the leading space ends the field, and the rest of the file
becomes a syntax error. `dpkg-deb --build` reports it as
`parsing file 'DEBIAN/control' near line N`.

## Depends and version constraints

`Depends: libffi` is enough for this tree, because both halves of a pair are
built together and installed together. A version constraint is a promise you
have to keep:

| Form | Meaning |
|---|---|
| `libffi` | any version |
| `libffi (>= 3.8.2)` | at least 3.8.2 |
| `lib32-glibc` | the 32-bit package, by its own name, not `glibc:i386` |

The names in `Depends` are this tree's names, not Debian's. `lib32-glib` is not
`libglib2.0-0:i386`; do not mix packages from a Debian archive with these.
Nothing in this tree installs from `deb.debian.org`.

## Architecture and 32-bit packages

A 32-bit package is built with `-m32` and marked `Architecture: i386`. The
files go to `/usr/lib32`, and the package name keeps the `lib32-` prefix.

This is a deliberate departure from Debian's multiarch scheme, where a 32-bit
library has the same name as the 64-bit one and an `:i386` suffix that selects
the copy. Multiarch expects `/usr/lib/i386-linux-gnu`; StormFS keeps 32-bit
files in `/usr/lib32`, the same path the pacman tree uses, so a package built
by one tree works on a system built by the other.

`dpkg --print-foreign-architectures` will be empty here. That is correct: the
tree does not use foreign architectures.

## Scripts: postinst and friends

`pkgs/dbus/build.sh` and `pkgs/lib32-glibc/build.sh` add a `DEBIAN/postinst`.
It runs after the files land, as root:

```sh
#!/bin/sh
set -e
getent group messagebus >/dev/null 2>&1 || groupadd -r messagebus
...
exit 0
```

Rules that matter:

* `set -e` and an explicit `exit 0`. A postinst that returns non-zero leaves
  the package `half-configured`, and every later `apt-get install` stops with
  `dpkg --configure -a` advice.
* Do not start a service from a postinst in this tree. The service is enabled
  by a SysVinit link; starting a daemon inside a chroot starts nothing.
* Do not download anything. postinst runs at install time, possibly offline.

The four script names are `preinst`, `postinst`, `prerm`, `postrm`. They must
be executable (`chmod 0755`), or dpkg warns and ignores them.

## Building one by hand

To see the whole flow without the driver:

```sh
mkdir -p /tmp/p/DEBIAN /tmp/p/usr/bin
printf '#!/bin/sh\necho hi\n' > /tmp/p/usr/bin/hello
chmod 0755 /tmp/p/usr/bin/hello
cat > /tmp/p/DEBIAN/control <<'EOF'
Package: hello
Version: 1.0-1
Architecture: amd64
Maintainer: StormFS <stormfs@localhost>
Description: test package
 One line about it.
EOF
dpkg-deb --root-owner-group --build /tmp/p hello_1.0-1_amd64.deb
dpkg -i hello_1.0-1_amd64.deb
dpkg -L hello
dpkg -S /usr/bin/hello
dpkg -r hello
```

`--root-owner-group` makes every file `root:root` in the archive, which is what
a package needs and what a chroot build otherwise gets wrong.

## Removing and purging

```sh
apt-get remove glib      # files gone, conffiles stay
apt-get purge glib       # conffiles gone too
dpkg -L glib             # files the package owns
dpkg -S /usr/lib/libglib-2.0.so.0
dpkg -l | grep ^rc       # removed but not purged
```

`dpkg -l` shows two state letters per package: the first is the desired state,
the second the current one. `ii` is installed, `rc` is removed with conffiles
left behind, `iU` is unpacked but not configured.
