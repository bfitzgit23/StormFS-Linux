# Chapter 5: Final Preparations

## The environment stage 1 needs

Stage 1 runs as your own user, and the driver exports five values before it
starts the first package:

```sh
export LC_ALL=C
export LANG=C
umask 022
export LFS=/mnt/lfs
export LFS_TGT=x86_64-lfs-linux-gnu
export MAKEFLAGS="-j$(nproc)"
export PATH=$LFS/tools/bin:$PATH
```

`LC_ALL=C` and `LANG=C` keep every message and every generated file in the C
locale, so a compiler test does not depend on the language of your host.
`umask 022` keeps the files readable to the system's own users.

`PATH` puts `$LFS/tools/bin` first. That is the whole point of the toolchain:
from the first package of chapter 6 on, `gcc`, `ld` and `as` must be the ones
this build made, not the host's.

If you run a step by hand, source the same values first. A step run with the
host's `PATH` compiles against the host's C library and produces a package
that does not work in the chroot.

## The target directory layout

Before chapter 6 the target holds only what chapter 5 created:

```text
$LFS/
├── sources/            the tarballs and the unpacked trees
├── tools/              the cross toolchain (stage 1)
│   ├── bin/            x86_64-lfs-linux-gnu-gcc, ld, as, ...
│   ├── lib/            the toolchain's own libraries
│   └── $LFS_TGT/
├── usr/
│   ├── include/        the kernel headers, then the C library headers
│   ├── lib/            the C library, the dynamic loader
│   └── bin/            a few tools the C library installs
├── lib/                the loader links the C library needs
└── lib64 -> lib        on x86_64 only
```

The `tools` directory is temporary. It is on the host side, it is not part of
the finished system, and the archive of stage 4 leaves it out. The finished
system has its compiler in `/usr`, built in chapter 8.

On a partition that `disk.sh` just formatted, `$LFS` is empty. Create the FHS
tree before any stage runs, as root:

```sh
sudo ./bootstrap.sh layout
sudo ./bootstrap.sh layout --check
```

The stage runs `lfs-scripts/layout.sh`, which is chapter 7's "Creating the
Directories" done on the host: `/usr`, `/etc`, `/var`, `/boot`, `/home`,
`/opt`, `/srv`, `/media`, `/proc`, `/sys`, `/dev`, `/run`, `/usr/local`, the
man and info trees, `/var/run -> /run`, `/root` at 0750, `/tmp` and `/var/tmp`
at 1777. It is idempotent, and `--dry-run` prints the commands without
running one. `blfs.sh` and `apt.sh` run the same script from their own
`layout` command, so the target tree is never missing when a build starts.

## The target triple

`LFS_TGT=x86_64-lfs-linux-gnu` is the triple the cross toolchain answers to.
It looks like a normal triple except for the vendor field `lfs`, which no
distribution uses. That field is the safety belt: a binary built with
`$LFS_TGT-gcc` cannot be confused with a host binary, and a `configure` script
that ignores `--host` shows up immediately as a failure to find the compiler.

The finished system is built with the plain triple `x86_64-pc-linux-gnu`,
which is what `makepkg.conf` sets:

```text
CARCH="x86_64"
CHOST="x86_64-pc-linux-gnu"
```

## Compile flags

Two sets of flags matter, and they come from different files:

* **The toolchain** uses the book's own flags per package. Do not add `-O3`
  or `-march=native` here: the C library and the compiler must be built the
  way the book says, or later packages fail in ways that are hard to trace.
* **The packages of chapter 8** are built by `makepkg`, which reads
  `/etc/makepkg.conf`. The book's file sets:

```text
CFLAGS="-march=x86-64 -mtune=generic -O2 -pipe -fno-plt -fexceptions \
        -Wp,-D_FORTIFY_SOURCE=3 -Wformat -Werror=format-security \
        -fstack-clash-protection -fcf-protection \
        -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer"
LDFLAGS="-Wl,-O1 -Wl,--sort-common -Wl,--as-needed -Wl,-z,relro -Wl,-z,now \
         -Wl,-z,pack-relative-relocs"
```

These flags assume a CPU newer than an original x86-64. On a very old
machine, `-fcf-protection` and `-z pack-relative-relocs` may fail; lower them
in `/etc/makepkg.conf` inside the target before chapter 8, and note what you
changed.

## SBUs

An **SBU** is the time it takes to build a reference package with the same
machine and flags. The LFS book uses `binutils` pass 1 as the reference.

SBU numbers are for planning, not for measuring. On a modern machine the whole
book is a working day; on a laptop with a spinning disk it is two or three
days. The table in [Chapter 2](02-how-to-build.md) is a rough guide for a fast
machine.

What matters more than the total is the shape: the toolchain in Part III is
slow and small, the base system in Part IV is slow and large, and the kernel
is somewhere between.

## Test suites

The book runs a test suite after most packages. This tree does not: the
generated step scripts in `steps/` contain the build and install commands, and
`makepkg.conf` sets `BUILDENV=(... check ...)`, so a `check()` function runs
when a PKGBUILD has one.

Guidance for a first build:

* **Run nothing extra.** The book's test suites roughly double the build time
  and a failure in one of them is usually a host problem, not a package
  problem.
* **Run `glibc` and `gcc` tests on a second build**, once you know the build
  works. Their failures are the ones worth acting on.
* **Skip `perl` and `python` tests** unless you are debugging those packages.
  They are long and their failures are frequently environmental.

The one test this book does keep is the check that the toolchain works, in
[Chapter 6](06-cross-toolchain.md): a tiny C program built with the cross
compiler and read with `readelf`. It costs seconds and catches the worst
failure early.

## Ready to build

With `$LFS` mounted, the sources downloaded and the environment set, stage 1
can start:

```sh
$ ./bootstrap.sh 1
```

The next chapter explains what the first five packages do and why the order in
`steps/chapter05.order` cannot change.
