# Chapter 10: The Supplemental LFS Set

## What SLFS is

The Supplemental Linux From Scratch book lists packages the other books leave
out: servers, graphics tools, window managers, emulators, games and SVR4
tooling. In this tree it is one group of 140 packages, built from
`manifest/slfs.conf` in book order.

<https://www.linuxfromscratch.org/slfs/view/dev-sysv/>

```sh
sudo ./blfs.sh slfs
```

Two to four hours on 8 cores, depending on how many Rust packages you build.

## Toolchains come first

Three packages in the group are prebuilt images, because those compilers cannot
bootstrap themselves from source alone:

| Recipe | Installs | Used by |
|---|---|---|
| `pkgs/go-bin` | Go 1.27.5 in `/usr/lib/go` | the Go page |
| `pkgs/jdk-bin` | Temurin JDK 17 in `/opt/openjdk-17-bin`, link `/opt/jdk` | Java, PrismLauncher |
| `pkgs/rust-bin` | Rust 1.100.1 in `/usr` | eza, fd, ripgrep, helix, typst, jaq, tealdeer, alacritty, fish |

They are listed before the manifest in `manifest/blfs.conf`, so `rustc` and
`cargo` exist when the first Rust package builds.

## Rust packages

Eleven packages in the set are Rust programs. Their build system is cargo, and
the generated recipe detects it:

```sh
cargo build --release --locked
cargo install --path . --root "$pkgdir/usr" --locked --no-track --force
```

`--locked` keeps the versions in `Cargo.lock`. Cargo fetches crates at build
time, so the **build host needs network access**; a build behind a proxy fails
here, not at configure.

## The dependencies in this table

The `depends` column comes from each book page's **Required** block, not from the
full dependency list. That distinction matters:

* a package the page only calls Recommended or Optional is not a dependency, so
  `flatpak` no longer pulls `libXau` and `foot` no longer pulls `fcft` (it
  fetches its own copy),
* a required package that this build does not produce (ICU, Mesa, FFmpeg) is
  left out of the row; pacman checks it at install time and refuses with a clear
  message,
* required packages the build does produce were added back where the page lists
  them (`alacritty` needs `fontconfig`, `freetype`, `libxcb` and
  `libxkbcommon`).

The name matching is by whole word: `glib` does not match `glibc`, and
`freetype` does match `FreeType2`.

## Patches

The SLFS book applies patches to several packages. Each patch is the ninth field
of the row as a `url,sha256` pair, sometimes more than one:

```text
libxml2|...|https://.../libxml2-2.15.1.tar.xz|<hash>|...|...|...||https://.../patch1.patch,<hash> https://.../patch2.patch,<hash>
```

`ports.sh` writes each patch into `source=()`, checks its hash and applies it
with `patch -Np1` in `prepare()`.

## What is not in the group

`manifest/slfs.conf.unsupported` lists the book pages that are not built, with
the reason for each:

| Reason | Examples |
|---|---|
| needs a git checkout, not a tarball | Dolphin, PCSX-Redux, Monero |
| several tarballs on one page | OBS Studio, Hyprland, libdatachannel |
| needs Qt6 modules not built here | PrismLauncher (needs QtDeclarative) |
| needs a cross toolchain | the MIPSel page |

Write a recipe in `pkgs/`, or install the missing toolchain first, then move the
row into `manifest/slfs.conf`.

## Building a single package

The group is one long run. To build one package out of order:

```sh
# the port must exist first
./blfs.sh ports
sudo sh -c '. ./lib/common.sh; . ./lib/ports.sh; \
    build_pkg mypkg work/ports/mypkg'
```

Or add a temporary group to `manifest/blfs.conf`:

```text
test|mypkg|manifest:slfs.conf
```

That builds every row of the file, so use it only when you mean it.

## Check the result

```sh
sudo chroot /mnt/lfs pkg-config --modversion gtk+-3.0
sudo chroot /mnt/lfs which eza fd rg helix fish
sudo chroot /mnt/lfs pacman -Q | wc -l
```

A missing Rust binary usually means the SLFS group stopped earlier: the group
stops at the first failing package, and later packages have no state line.
