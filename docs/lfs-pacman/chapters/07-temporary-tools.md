# Chapter 7: Cross Compiling Temporary Tools

## What this chapter is for

After chapter 5 you have a compiler that produces target binaries, and nothing
to compile with it. No shell, no `sed`, no `make`. Chapter 6 builds enough
tools to run a build **inside** the target: a shell, the core utilities, and a
second `gcc` that runs on the target rather than on the host.

Every package here is temporary. Chapter 8 rebuilds most of them from source
in the chroot, and the finished system keeps none of these copies. They are
still worth the hours: without them the chroot cannot run a single build.

## The order

`steps/chapter06.order`:

```text
m4
ncurses
bash
coreutils
diffutils
file
findutils
gawk
grep
gzip
make
patch
sed
tar
xz
binutils-pass2
gcc-pass2
```

The order is not alphabetical by accident. `m4` comes first because `gawk`
and `binutils` need it. `ncurses` before `bash`, because `bash` links it.
`gcc-pass2` is last because it needs the results of everything before it.

## What a cross build looks like

Every step in this chapter is a normal configure, with two flags that make it
cross:

```sh
./configure --prefix=/usr \
            --host=$LFS_TGT \
            --build=$(build-aux/config.guess)
make
make DESTDIR=$LFS install
```

* `--host=$LFS_TGT` says the program will run on the target.
* `--build=...` names the machine doing the build. `config.guess` answers it.
* `--prefix=/usr` is the prefix in the **target**, not on the host.
* `make DESTDIR=$LFS install` writes into the target.

That is the whole trick. The host's `make` runs the compiler, the compiler
produces target objects, and the install lands in `$LFS`.

Two examples from the tree:

```sh
# steps/chapter06/m4.sh
sed -i 's/IO_ftrylockfile/IO_EOF_SEEN/' lib/*.c
echo "#define _IO_IN_BACKUP 0x100" >> lib/stdio-impl.h
./configure --prefix=/usr --host=$LFS_TGT \
            --build=$(build-aux/config.guess)
make
make DESTDIR=$LFS install
```

```sh
# steps/chapter06/bash.sh
./configure --prefix=/usr \
            --build=$(sh support/config.guess) \
            --host=$LFS_TGT \
            --without-bash-malloc
make
make DESTDIR=$LFS install
ln -sv bash $LFS/bin/sh
```

The `sed` in `m4` and the `--without-bash-malloc` in `bash` are not
decoration. They are fixes for problems that appear exactly at this point,
when the temporary C library is new and the host's headers are gone.

## binutils pass 2 and gcc pass 2

The two `-pass2` entries reuse the same tarballs as pass 1. The driver knows
this:

```sh
case $1 in
    binutils-pass1|binutils-pass2) ls "$SOURCES"/binutils-*.tar.* | head -n1 ;;
    gcc-pass1|gcc-pass2|libstdc++) ls "$SOURCES"/gcc-*.tar.* | head -n1 ;;
    linux-headers) echo "$SOURCES/linux-$KERNEL.tar.xz" ;;
esac
```

`binutils-pass2` builds the binary utilities again, this time so they run on
the target and work with the C library you installed. `gcc-pass2` builds a
compiler that runs on the target (`--host=$LFS_TGT`) and links the temporary
C library, and finishes with:

```sh
ln -sv gcc $LFS/usr/bin/cc
```

After this step `$LFS/usr/bin/gcc` exists and runs inside the chroot. That is
what chapter 8 uses for the real build.

**Known gap in this tree.** `steps/chapter06/gcc-pass2.sh` begins with a patch
line that has no file name:

```sh
patch -Np1 -i ../
```

On a first run this fails, and with `set -e` the step stops before it builds
anything. The book applies a specific patch there. Either name it from the
chapter or delete the line if your `gcc` tarball needs no patch:

```sh
$ sed -i '/^patch -Np1 -i \.\.\/$/d' steps/chapter06/gcc-pass2.sh
```

Do that in the host tree (`lfs-scripts/steps/`), not in the copy under
`$LFS/sources`, because stage 2 overwrites the copy.

## Running the chapter

```sh
$ ./bootstrap.sh 1
```

Stage 1 runs chapter 5 and then chapter 6 in one go, so this chapter has no
separate command. The driver prints `==> <name>` before each step and skips a
step only when it cannot find the tarball:

```text
==> m4
==> ncurses
==> bash
...
skip gcc-pass2 (no source archive)
```

A `skip` line for a package you need is a download problem, not a build
problem: run `./bootstrap.sh sources` again.

## When a step fails

Read the last lines of the output. The step scripts run with `set -e`, so the
build stopped at the first failing command, and the message above the stop
names the package that failed.

Two failures are common here and both have simple causes:

* **`configure: error: cannot run C compiled programs`** — the cross compiler
  cannot link. The C library did not install where the linker expects. Go back
  to [Chapter 6](06-cross-toolchain.md) and check the `readelf` line.
* **`/usr/bin/ld: cannot find -lc`** — the target C library is missing or the
  linker is looking in the host's directories. Check `$LFS/usr/lib` with `ls`.

To re-run one step by hand after a fix:

```sh
$ export LFS=/mnt/lfs LFS_TGT=x86_64-lfs-linux-gnu
$ export PATH=$LFS/tools/bin:$PATH MAKEFLAGS="-j$(nproc)"
$ cd $LFS/sources/<package-dir>
$ sh /path/to/lfs-scripts/steps/chapter06/<name>.sh
```

`<package-dir>` is the directory the tarball unpacked to, for example
`bash-5.3`. The driver removes nothing, so the tree is still there.

## What you have when chapter 6 is done

* a shell, the core utilities and an editor-free set of text tools in `$LFS`,
* a `gcc` in `$LFS/usr/bin` that runs inside the chroot,
* the binary utilities for the target,
* `$LFS/bin/sh` as a symlink to `bash`.

There is no `/etc`, no package database and no boot script yet. The next
chapter enters the chroot, creates the directory layout, installs `pacman`,
and from there every package is a `.pkg.tar.zst` installed from a local
repository.
