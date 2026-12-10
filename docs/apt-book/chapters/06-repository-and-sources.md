# Chapter 6: The Local Repository and sources.list

## Where the packages go

```text
/srv/apt/repo/               inside the target, on the target's disk
├── dpkg_1.23.12-1_amd64.deb
├── apt_3.3.9-1_amd64.deb
├── glib_2.90.2-1_amd64.deb
├── lib32-glib_2.90.2-1_i386.deb
├── Packages
└── Packages.gz
```

`APT_REPO` changes the path. It is a path **inside the target**, not on the
host; the driver writes it into the chroot.

## The Packages index

apt does not read a directory. It reads a `Packages` file that lists every
package, with its version, architecture, dependencies and the path to the file.
`dpkg-scanpackages` writes it:

```sh
cd /srv/apt/repo
dpkg-scanpackages . /dev/null > Packages
gzip -9c Packages > Packages.gz
```

`deb.sh` runs those two lines after every package build, so the repository is
never out of step with what is on disk. If a build is interrupted between the
`dpkg-deb` and the index, `./apt.sh repo` rebuilds the index alone.

Inspect an entry:

```sh
chroot /mnt/lfs grep -A6 '^Package: glib$' /srv/apt/repo/Packages
```

## The sources.list entry

`./apt.sh repo` writes one file:

```sh
/etc/apt/sources.list.d/stormfs.list
```

```text
deb [trusted=yes] file:///srv/apt/repo ./
```

| Part | Meaning |
|---|---|
| `deb` | binary packages (not `deb-src`) |
| `[trusted=yes]` | do not check a signature |
| `file:///srv/apt/repo` | a local directory, no network |
| `./` | the `Packages` file is in that directory |

Objectively, `[trusted=yes]` disables the only protection apt has against a
tampered package. It is acceptable here because the repository is built by the
same machine, from tarballs whose sha256 came from the manifest, and nothing
else can write to `/srv`. It is not acceptable if you publish the repository.

## Signing it

To publish packages and keep apt's protection:

```sh
# on the build machine
gpg --quick-generate-key "StormFS Repository <repo@stormfs>" rsa4096 sign 5y
gpg --export --armor repo@stormfs > /srv/apt/repo/stormfs.gpg

# in the target
cp /srv/apt/repo/stormfs.gpg /etc/apt/trusted.gpg.d/
# then drop [trusted=yes] from sources.list.d/stormfs.list
```

apt also wants `Release` and `InRelease` files for a signed repository. For a
local `file:` repository, the key and the `signed-by` option are enough.

## Updating apt's view

```sh
chroot /mnt/lfs apt-get update
chroot /mnt/lfs apt-cache policy glib
chroot /mnt/lfs apt-cache search xfce | head
```

`apt-get update` reads `Packages` and rebuilds `/var/lib/apt/lists`. A stale
index is the most common cause of "package has no installation candidate": the
package file is there, but `Packages` does not list it yet.

```sh
sudo ./apt.sh repo      # rebuild the index and the entry
```

## Using a network mirror instead

The same repository works over HTTP:

```text
deb [trusted=yes] http://stormfs.example/apt ./
```

or over https, after building GnuTLS and turning on `-DWITH_GNUTLS=ON` in
`pkgs/apt/build.sh` ([Chapter 3](03-bootstrapping-dpkg-and-apt.md)).

## Keeping the repository small

Every build leaves a `.deb` in `/srv/apt/repo`, including versions you replaced.
Delete the old files and rebuild the index:

```sh
chroot /mnt/lfs sh -c 'cd /srv/apt/repo && ls *.deb | grep -v "$(apt-cache policy glib | sed -n "s/.*Candidate: //p" | cut -d- -f1)"'
```

The simpler rule: when you rebuild a group with `FORCE=1`, clear the repository
first and let it fill again:

```sh
sudo rm -rf /mnt/lfs/srv/apt/repo/*
sudo ./apt.sh pm
```

You will rebuild dpkg and apt, which takes a few minutes. That is the price of
a clean repository.

## Backups

The repository and `/var/lib/dpkg` are the two things that make the system
repairable:

```sh
cp /var/lib/dpkg/status /var/lib/dpkg/status.bak
```

`status` is the list of installed packages and their state. A corrupted one is
the worst failure in this tree: dpkg can rebuild file lists from the packages,
but not the list of what is installed.
