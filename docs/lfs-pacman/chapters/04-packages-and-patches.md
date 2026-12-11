# Chapter 4: Packages and Patches

## One list for every file

Everything the build downloads is named in one file,
`lfs-scripts/files/sources.list`. Each line has three fields:

```text
# md5  filename  url
d772acfbd55a81644e9fe7b8189cd2a5  binutils-2.47.tar.xz  https://sourceware.org/pub/binutils/releases/binutils-2.47.tar.xz
7677da43ef759c68e005f5d4c37986a6  glibc-2.44.tar.xz  https://mirror.csclub.uwaterloo.ca/gnu/glibc/glibc-2.44.tar.xz
```

The fields are the checksum, the file name to save under, and the URL. The
order matters: the driver reads the line positionally.

* Field 1 is an **md5**, not a sha256. `-` means the book lists no checksum
  for that file, and the driver then downloads it unchecked.
* Field 2 is the name in `$LFS/sources`. A few files are renamed on the way,
  because the URL has no usable name of its own.
* Field 3 must be a full URL. `wget` fetches it, as the LFS book does; `curl`
  is used only when the host has no `wget`.

Patches are in the same list. They are ordinary small files and get the same
md5 check, so a damaged patch cannot be applied silently.

## Downloading

```sh
$ ./bootstrap.sh sources
```

The driver:

1. reads `sources.list`, skipping comments and empty lines,
2. skips a file that already exists in `$LFS/sources`,
3. downloads the rest with `wget --continue`, which resumes a partial file,
   under a 600-second wall clock per attempt, so a mirror that connects and
   then stalls cannot hang the run (see `NET_ATTEMPT_LIMIT`),
4. checks each md5 with `md5sum -c`, and stops on a mismatch,
5. downloads the kernel tarball as `linux-$KERNEL.tar.xz` last, because the
   kernel is not in `sources.list`.

A second run after a network drop resumes where it stopped: the files already
present are skipped, so only the missing ones are fetched.

The package builds reuse these files. `/etc/makepkg.conf` sets
`SRCDEST=/sources`, so `makepkg` finds a tarball that the driver downloaded
and does not fetch it a second time. The same file sets the download agent to
`/usr/bin/fetch`, a small wrapper that runs `wget` when the target has it and
`curl` before that: chapter 7 writes the file, and `wget` is built in chapter 8.
If `makepkg` ever has to download a source that `/sources` does not have, it
runs as the `pacman` user and cannot write there; run `./bootstrap.sh sources`
as root instead.

A source with no URL is not a download. `pacman.conf` and `makepkg.conf` are
plain file names, and a `file://` source is the same thing written out. For
both, `fetch` copies the path with `cp`; `wget` and `curl` cannot read a bare
path.

The whole set is about 1.5 GB, and unpacked trees take another 3 GB or so
during the build, which is why [Chapter 3](03-preparing-the-host.md) asks for
5 GB free in `$LFS/sources`.

## Why md5

The book this tree follows lists md5 sums, and the driver checks what the book
lists. An md5 catches a truncated or corrupted download, which is the common
failure. It is not a defence against a forged file.

The package builds use their own checksum arrays, and there the two files
disagree:

* every PKGBUILD in `lfs-scripts/pkgs` carries `md5sums=(...)`, as the book
  prints it;
* `files/makepkg.conf` sets `INTEGRITY_CHECK=(sha256)`.

`makepkg` verifies the array named in `INTEGRITY_CHECK`. If your `makepkg`
stops with a missing `sha256sums` array, set `INTEGRITY_CHECK=(md5)` in
`/etc/makepkg.conf` or pass `--skipinteg` to `mkpkg`. The sources are already
checked by `bootstrap.sh sources`, so skipping the second check does not
download anything new. This tree was never built, so which form your
`makepkg` demands is untested here.

## The three URLs that moved

Three sources in the book no longer serve the file. They are repointed to
hosts that do, and the replacement was checked against the book's checksum:

| File | Problem | Now served from |
|---|---|---|
| `pacman-7.0.0.tar.xz` | `sources.archlinux.org` returned 404 | the GitLab release asset of the same version, identical file (md5 `e17ef35f24ad3b3dd3f8ee963554ba37`) |
| `docbook-xml-4.5.zip` | `docbook.org` returned 404 | `oasis-open.org`, same md5 as the book lists |
| `lfs-bootscripts-20250827.tar.xz` | the `12.3-rc0` path does not exist | `downloads/development/` |

When a URL breaks again, change it in `sources.list` and keep the md5. If the
file itself changed, the md5 must change too, and that is a decision to make
in the open: a new file may need a patch that the old one did not.

## The kernel

The kernel tarball is downloaded by the driver, not listed in
`sources.list`, because the version is a variable:

```sh
$ ./bootstrap.sh sources           # linux-7.3.8.tar.xz
# KERNEL=7.4-rc6 ./bootstrap.sh sources
```

The URL is built from the version: `v7.x/` for a stable release,
`v7.x/testing/` for a release candidate. A first release in a series is named
`7.4`, never `7.4.0`, so `KERNEL=7.4.0` is shortened to `7.4`.

The kernel is unpacked into `$LFS/sources`, not into `$LFS/usr/src`, so stage
2's copy of `lfs-scripts/` and the kernel tree do not overlap.

## Checking the set by hand

```sh
$ cd $LFS/sources
$ for f in *; do
    [ -f "$f" ] || continue
    echo "$f  $(du -h "$f" | cut -f1)"
  done | sort
```

A file of the wrong size is a truncated download: delete it and run
`./bootstrap.sh sources` again. A file of the right size that fails its md5 is
a changed upstream release: compare the URL with the book before you accept
it.

## What comes next

With the sources in place and the checks passed, the next chapter sets the
environment and explains what the size of a package means, so you can tell a
slow step from a stuck one.
