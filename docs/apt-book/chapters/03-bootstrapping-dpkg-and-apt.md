# Chapter 3: Bootstrapping dpkg and apt

## The chicken and the egg

Every package in this tree is installed with `apt-get`. apt needs dpkg. dpkg
needs nothing but libc. So the `pm` group builds two packages in order, and the
first one is installed without a package manager:

```text
dpkg -> installed with dpkg-deb (the first .deb on the system)
apt  -> installed with apt-get, which now exists
```

```sh
sudo ./apt.sh pm
```

## dpkg

```sh
./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
    --disable-dselect --disable-start-stop-daemon \
    --without-selinux --without-libselinux
```

| Switch | Why |
|---|---|
| `--disable-dselect` | the command is gone from Debian; do not ship the wrapper |
| `--disable-start-stop-daemon` | the SysVinit base already ships that binary; two owners is a file conflict |
| `--without-selinux --without-libselinux` | the base has no libselinux |

dpkg installs its database in `/var/lib/dpkg`. It also installs
`/etc/dpkg/`, `dpkg-deb`, `dpkg-query`, `dpkg-scanpackages` (as part of
`dpkg-dev`, which is why the host check asks for it) and the maintainer script
interpreter.

Check it before you build apt:

```sh
sudo chroot /mnt/lfs dpkg --version
sudo chroot /mnt/lfs dpkg-deb --help | head -3
```

`dpkg-deb --root-owner-group` must appear in the help output. It arrived in
dpkg 1.19; on anything older, the tree's package builds produce files owned by
whoever ran the build.

## apt

apt builds with cmake, and the recipe chooses its features instead of letting
cmake find them:

```sh
cmake -S . -B build -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release \
    -DWITH_GNUTLS=OFF -DWITH_DOC=OFF -DUSE_NLS=OFF \
    -DWITH_SYSTEMD=OFF -DBUILD_TESTING=OFF \
    -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var
```

| Switch | Why |
|---|---|
| `-DWITH_GNUTLS=OFF` | the repository is a `file:` URL, so the TLS method is not needed |
| `-DWITH_DOC=OFF` | no docbook or po4a in the target |
| `-DUSE_NLS=OFF` | no translation catalogs |
| `-DWITH_SYSTEMD=OFF` | SysVinit only, as everywhere in this tree |
| `-DBUILD_TESTING=OFF` | no test suite in the target |

The GnuTLS decision has a consequence: `apt-get` works with the local
repository only. To use an https mirror later, build GnuTLS, change the switch
to `ON`, and rebuild.

## The state of a new dpkg install

dpkg needs its own bookkeeping files to exist, and a fresh base has none:

```sh
sudo chroot /mnt/lfs mkdir -p /var/lib/dpkg/{info,updates,triggers}
sudo chroot /mnt/lfs touch /var/lib/dpkg/status /var/lib/dpkg/available
```

The dpkg package creates them, because `make install` does. If `dpkg -l` prints
`dpkg: error: failed to open package info file '/var/lib/dpkg/status'`, this is
the file that is missing.

## apt needs a sources.list

Before the first `apt-get update`, apt has no repository. `./apt.sh repo`
creates the entry and the index:

```sh
sudo ./apt.sh repo
```

It writes `/etc/apt/sources.list.d/stormfs.list`:

```text
deb [trusted=yes] file:///srv/apt/repo ./
```

and runs `dpkg-scanpackages` in `/srv/apt/repo` to build `Packages` and
`Packages.gz`.

`[trusted=yes]` means "no signature required". That is fine for a repository on
the system's own disk, built by the same machine. It is not fine for a
repository you publish: add a GPG key and drop the option
([Chapter 6](06-repository-and-sources.md)).

## The first install

`pkgs/dpkg/build.sh` ends with `deb_pack`, `deb_index` and then a plain
`dpkg-deb -i`, because apt does not exist yet. `pkgs/apt/build.sh` ends with
`deb_install_deb`, which is the normal apt path:

```sh
apt-get update
apt-get install -y apt
```

From that point every package in the tree installs the same way.

## Check the pair

```sh
sudo chroot /mnt/lfs dpkg -l | head
sudo chroot /mnt/lfs apt-get --version
sudo chroot /mnt/lfs apt-get update
sudo chroot /mnt/lfs apt-cache policy dpkg apt
```

`apt-cache policy` must show `file:/srv/apt/repo` as the origin. If it shows
nothing, the sources.list entry or the `Packages` index is missing.

## What can go wrong here

**`dpkg-deb: error: ... is not a Debian format archive`**
The staging directory has no `DEBIAN/control`, or the version string is invalid
(no underscore, no space). Read the control file the build wrote.

**`apt-get: command not found` after building apt**
apt installed into a prefix other than `/usr`. Check
`-DCMAKE_INSTALL_PREFIX` and `CMAKE_INSTALL_SYSCONFDIR`.

**`dpkg: dependency problems prevent configuration`**
A `Depends` entry names a package that is not installed. Install it first or
remove the entry from the manifest row.
