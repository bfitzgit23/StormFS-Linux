# Chapter 13: The Supplemental LFS Set

## The slfs group

```sh
# ./blfs.sh slfs
```

The group is the Supplemental Linux From Scratch book - the pages that neither
LFS nor BLFS covers - plus the three prebuilt toolchains it needs. 143
packages: 140 rows of `manifest/slfs.conf`, and three PKGBUILDs in front of
them.

## The toolchains come first

| Package | Version | Installs to |
|---|---|---|
| go-bin | 1.27.5 | `/usr/lib/go`, links in `/usr/bin` |
| jdk-bin | 17.0.21.1 | `/opt/openjdk-17`, link `/opt/jdk` |
| rust-bin | 1.100.1 | `/usr` and `/usr/lib/cargo` |

They are prebuilt images, not builds. `go-bin` unpacks the official tree to
`/usr/lib/go`, symlinks `go` and `gofmt` into `/usr/bin`, and writes
`/etc/profile.d/go.sh` with `GOROOT` and the `PATH` entry. `jdk-bin` unpacks
the Temurin JDK to `/opt/openjdk-17`, leaves `/opt/jdk` as a symlink back to
that name, and writes `/etc/profile.d/jdk.sh`. `rust-bin` runs the tarball's `install.sh` with
`DESTDIR`:

```sh
DESTDIR="$pkgdir" ./install.sh --prefix=/usr --disable-ldconfig
```

`--disable-ldconfig` matters: inside `makepkg` the tool must not call
`ldconfig` on the host. The package's `post_install` does it once, on the
target after the files are in place.

Why prebuilt: compiling a Go toolchain, an OpenJDK and a Rust compiler from
source is hours of work, and the upstream builds are reproducible and signed.
The SLFS book uses the same binaries.

## The 140 rows

The rest of the group is a manifest table, so every entry is a generated
PKGBUILD with a version, a URL, a sha256 and a `depends` line taken from the
book page's **Required** block. That last part is the useful one: the table is
also the build order, so a package that needs a library from the same table
builds after it.

What is in the set:

* **Rust programs**: eza 0.23.5, fd 10.5.0, ripgrep 15.2.0, helix 25.07.1,
  typst 0.15.1, alacritty 0.17.0, jaq 3.1.1, tealdeer 1.9.0, and PrismLauncher
  11.1.1.
* **Shells and terminal tools**: fish 4.9.3, btop 1.4.7, cava 1.0.0.
* **Emulators**: melonds 1.1, mgba, pcsx2, openttd 15.3 and others.
* **Libraries and build tools** the set needs: asio 1.38.2, capstone 5.0.9,
  cglm 0.9.6, autoconf-archive 2024.10.16, byacc 20260126, and more.

```sh
$ ./blfs.sh deps slfs | wc -l
143
```

## Cargo needs the network

The Rust packages build with `cargo`, and `cargo` fetches the crates from
crates.io at build time. The `makepkg` run happens inside the target chroot, so
the *target* needs network access, not just the host. If the chroot has no
network, a Rust package fails at the first download.

If you want the full set without that, build the Rust packages on a host with
network access and copy the resulting `.pkg.tar.zst` files into
`/srv/pacman/repos/lfs`:

```sh
# cp *.pkg.tar.zst /mnt/lfs/srv/pacman/repos/lfs/
# repo-add /mnt/lfs/srv/pacman/repos/lfs/lfs.db.tar.xz \
	/mnt/lfs/srv/pacman/repos/lfs/*.pkg.tar.zst
# chroot /mnt/lfs pacman -Sy slfs-package-name
```

## PrismLauncher needs Qt6

`prismlauncher` 11.1.1 is in the table with `qtbase` in its `depends` column.
That is why the group order puts `qt6` before `slfs`:

```text
kernel, drivers, x11, multilib, desktop, extras, qt6, slfs, installer
```

Build `qt6` first, or `prismlauncher` fails at cmake with a Qt6 error. The
driver does not build it for you: `blfs.sh slfs` builds one group.

## What is not in the table

`manifest/slfs.conf.unsupported` lists 31 pages that need work a tarball row
cannot express, and says why for each. Examples:

| Page | Why not a row |
|---|---|
| Dolphin | built from a git clone, not a tarball |
| PCSX-Redux | git clone only |
| Mupen64Plus Components | several components from different repositories |
| FluidSynth | three tarballs, one of them a soundfont |
| libime | two tarballs (libime and kenlm) |
| Anthy | Debian source archive, unpacked by hand |
| inxi | Perl script, installed by hand |

Each of those is a candidate for a hand-written PKGBUILD in `pkgs/`, exactly
like the extras in chapter 11. Until then they are not built.

## Running part of the set

```sh
$ ./blfs.sh deps slfs | head -20
go-bin
jdk-bin
rust-bin
asio
autoconf-archive
...
```

`blfs.sh slfs` builds every package in that order. To build one:

```sh
# inside the target
# mkpkg /sources/blfs-ports/<name>
```

The ports are already in the target at `/sources/blfs-ports/`, because the
driver copies each package there before it builds it. A package that was built
earlier is copied again only when you run the group.

## State and resume

Each package records one line:

```text
pkg:go-bin=ok
pkg:rust-bin=ok
pkg:ripgrep=fail
```

Re-run the same command and only `fail` and `running` are repeated. `FORCE=1`
builds everything again:

```sh
# FORCE=1 ./blfs.sh slfs
```

> **Not verified:** no package of this group was built here. The versions are
> the manifest's; the Rust packages have not been compiled against these
> toolchains and the cargo downloads have not been tried from a chroot.
