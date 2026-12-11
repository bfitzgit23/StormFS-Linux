# Chapter 12: Troubleshooting

## Start with the log

```sh
./apt.sh status | grep -v ' ok '
tail -n 60 logs/pkg/<name>.log
```

A group stops at the first failing package, so the last log you see is often
not the one that failed. `./apt.sh status` names the `fail` and `running` steps.

## Errors from the build

**`sha256 mismatch: <file>`**
Upstream replaced the tarball, the download is truncated, or the row is wrong.
Delete the file from `/sources/apt-cache` in the target and try again. If it
still fails, compute the hash of the downloaded file and compare it with the
row.

**the build runs in the wrong directory**
`deb_unpack` prints the one top-level directory of the archive. When the
archive has exactly one, that is the source tree. When it has none, the files
land in `/sources/apt-work/src` and that path is printed, as with
`broadcom-wl`. Everything after `_src=$(deb_unpack)` starts there, so a recipe
that needs a subdirectory must change into it itself.

**`unknown archive type: <file>`**
`deb_unpack` reads `.tar`, `.tar.gz`, `.tar.xz`, `.tar.bz2`, `.tgz`, `.tar.zst`
and `.zip`. A `.run`, a `.deb` or a vendor bundle needs a hand-written recipe.

**`patch failed: <file>`**
The patch expects a different source version, or `-p1` is the wrong strip
level. Patches in the table are applied with `-p1`; check with
`patch --dry-run -Np1 -i <file>` in the unpacked tree.

**`cargo: command not found`**
A Rust package in the SLFS group needs the toolchain. Install Rust before the
group ([Chapter 9](09-desktop-groups.md)).

**`meson.build` present, but the `--libdir` is wrong**
A 32-bit meson package must pass `--libdir=lib32`, not `/usr/lib32`. Check the
`.pc` file: `pkg-config --libs` must print `-L/usr/lib32`.

## Errors from dpkg

**`dpkg-deb: error: parsing file 'DEBIAN/control' near line N`**
The Description long line has no leading space, or the Version has no `-1`
revision. See [Chapter 2](02-deb-package-format.md).

**`dpkg: error: failed to open package info file '/var/lib/dpkg/status'`**
The dpkg database files do not exist. The dpkg package creates them; if you
installed it by hand, create them:

```sh
mkdir -p /var/lib/dpkg/{info,updates,triggers}
touch /var/lib/dpkg/status /var/lib/dpkg/available
```

**`dpkg: dependency problems prevent configuration of <name>`**
A `Depends` entry names a package that is not installed. Either install it
first or drop the entry from the manifest row and run `./apt.sh ports`.

**`<path> exists in filesystem` from another package**
Two packages ship the same file. `dpkg -S <path>` names the owner. Fix the
recipe; do not use `--force-overwrite` to get past it.

**`package is in a very bad inconsistent state`**
A build died mid-install. Repair, then rebuild:

```sh
dpkg --configure -a
apt-get -f install
dpkg --remove --force-remove-reinstreq <name>
```

**A postinst leaves the package `half-configured`**
The script returned non-zero. Run it by hand to see why:

```sh
/var/lib/dpkg/info/<name>.postinst configure
```

Then fix `pkgs/<name>/build.sh`; the script is inside the package.

## Errors from apt

**`Package <name> has no installation candidate`**
The repository index is stale. `./apt.sh repo`, then `apt-get update`.

**`Failed to fetch file:/srv/apt/repo/...`**
The `.deb` named in `Packages` is gone from the directory. Delete `Packages`
and `Packages.gz` and run `./apt.sh repo`.

**`The following signatures couldn't be verified`**
The sources.list entry has no `[trusted=yes]` and no key. Either add the option
for a local repository, or install the key ([Chapter 6](06-repository-and-sources.md)).

**`Could not get lock /var/lib/dpkg/lock-frontend`**
Another dpkg or apt is running, often the one you started from a second shell.
Wait, or kill it and run `dpkg --configure -a`.

**`apt-get` works, but the package is not in the cache**
`apt-cache policy <name>` shows whether apt sees it. `Origin: file:/srv/apt/repo`
is what you want; nothing means the index or the entry is missing.

## Errors from the chroot

**`chroot: failed to run command '/usr/bin/env'`**
`/dev` or `/proc` is not mounted, or the binary is missing. `apt.sh` mounts
them; a hand-run `chroot` does not.

**`mount: /mnt/lfs/dev: target is busy`**
A hard exit left mounts behind:

```sh
sudo umount -R /mnt/lfs/run /mnt/lfs/sys /mnt/lfs/proc /mnt/lfs/dev
```

**Out of disk, no error message**
`df -h /mnt/lfs`. The repository keeps every `.deb` and every build keeps a
cached tarball: 40 GB disappears quietly.

## What this book cannot help with

Nothing here was built. dpkg, apt, the generated ports, the postinst scripts and
the repository flow were written and checked, not run. When something fails,
the log is the only evidence, and the fix is usually one field in a table row.
