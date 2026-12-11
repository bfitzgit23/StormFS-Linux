# Chapter 18: Step Notes

The chapters say what to run and why. This appendix is the lookup table for
when a step fails: one note per script, with the command it runs, the paths it
writes, and one check that tells you whether it did its work.

Nothing here was run. This machine has no LFS target and no root, so every
"check" below is a command to run on your own target, not a result that was
seen here.

## How to read a note

Each note has the same three lines:

| Line | Meaning |
|---|---|
| **Runs** | the command from the script, shortened to the part that matters |
| **Writes** | the files or directories the step produces |
| **Check** | one command that fails or prints nothing when the step did not work |

The scripts live in `lfs-scripts/steps/`. The driver copies them into the
target and runs them; the order comes from the `.order` files in the same
directory.

## Driver stages

`lfs-scripts/bootstrap.sh <stage>` is the only command you need. There are
eleven stages.

### host

- **Runs** `. lfs-scripts/deps.sh`, which prints what the base build needs and
  the exact install command for this host's package manager. With `--install`
  it runs that command.
- **Writes** the host's package database; nothing inside `$LFS`.
- **Check** `./bootstrap.sh host` prints no `missing host tools` line.
- **Note** the tool names per distribution live in `scripts/host-deps.sh`. On
  Gentoo every tool maps to a category/package atom, because Gentoo has no
  `dpkg-dev` package at all (`dpkg` is `app-arch/dpkg`).

### disk

- **Runs** `lfs-scripts/disk.sh <device>`: `wipefs -a`, then `sgdisk` (GPT: 512
  MiB EFI partition plus an ext4 root) or `parted` (MBR: one ext4 root), then
  `mkfs.vfat -F32` and `mkfs.ext4 -F`, then `mount` at `$LFS` and, for GPT,
  `$LFS/boot/efi`.
- **Writes** the partition table and filesystems of the device, and the two
  mounts. It reads nothing under `$LFS`.
- **Check** `lsblk -f <device>` shows `vfat` on partition 1 and `ext4` on
  partition 2, and `findmnt $LFS` names the device.
- **Note** it erases the whole disk. It refuses when anything on the disk is
  mounted, it reads the device path back from you before it writes, and
  `--dry-run` prints every command without running one. `--bios` gives the MBR
  layout, `--esp-size` changes the EFI partition, `--yes` skips the question.

### layout

- **Runs** `lfs-scripts/layout.sh`: `install -d` for the FHS tree of chapter 7
  (`/usr`, `/etc`, `/var`, `/boot`, `/home`, `/opt`, `/srv`, `/media`, `/proc`,
  `/sys`, `/dev`, `/run`, `/usr/local`, the man and info trees), `ln -sfn /run
  var/run` and `/run/lock var/lock`, `/root` at 0750, `/tmp` and `/var/tmp` at
  1777, then `chown root:root` and `chmod 0755` on `$LFS`.
- **Writes** the directories, the two links and the modes under `$LFS`. It
  creates `$LFS` itself when the mount point is empty. It is idempotent.
- **Check** `sudo ./bootstrap.sh layout --check` prints nothing and exits 0.
- **Note** it needs root, and it refuses `/`, `/usr`, `/etc`, `/var`, `/home`
  and paths below them. `--dry-run` prints the commands and touches nothing.
  `blfs.sh` and `apt.sh` run the same script from their `layout` command, and
  from the first build step when the tree is missing.

### umount

- **Runs** `lfs-scripts/disk.sh umount`: `umount $LFS/boot/efi`, then
  `umount $LFS`, and only when `mountpoint -q` says they are mounted.
- **Writes** nothing; it releases the mounts so the partition can be checked or
  repartitioned.
- **Check** `findmnt $LFS` prints nothing.
- **Note** stage 2 mounts `/dev`, `/proc`, `/sys` and `/run` itself and unmounts
  them when it finishes, so `umount` only removes the two from the disk.

### sources

- **Runs** `wget` for every line of `files/sources.list` (`md5 file url`), then
  `md5sum -c` on each file, then the kernel tarball when `KERNEL=` names a
  version the list does not have.
- **Writes** `$LFS/sources/<name>.tar.*` for the 139 URLs of the list, the
  kernel among them.
- **Check** `ls "$LFS"/sources | wc -l` and `ls "$LFS"/sources/linux-7.3.8.tar.xz`.
  A `md5 mismatch` line names the file that must be downloaded again.
- **Note** `/etc/makepkg.conf` sets `SRCDEST=/sources`, so the package builds
  read these files and do not download them again. `DLAGENTS` calls
  `/usr/bin/fetch`, which runs `wget` after chapter 8, `curl` before it, and
  copies a local source (`pacman.conf`, `makepkg.conf`) with `cp`.

### 1 - the temporary toolchain

- **Runs** `_toolchain`: for each name in `steps/chapter05.order` and then
  `steps/chapter06.order`, it unpacks the tarball into `$LFS/sources` and runs
  `sh "$LFS/sources/<dir>/steps/chapter0X/<name>.sh"` in that directory.
- **Writes** `$LFS/tools` (the cross toolchain) and, from chapter 6, `$LFS/usr`,
  `$LFS/bin`, `$LFS/lib`.
- **Check** `$LFS/tools/bin/$LFS_TGT-ld --version` and
  `$LFS/usr/bin/$LFS_TGT-gcc --version` after chapter 6. This stage must not
  run as root; the driver refuses.
- **Failure signs** `missing source` means stage `sources` was not finished;
  `skip <name> (no source archive)` means the tarball name and the step name do
  not match.

### 2 - the base system

- **Runs** `_base`: mounts `/dev`, `/proc`, `/sys`, `/run` under `$LFS`, copies
  `steps/`, `pkgs/` and `files/` to `$LFS/sources/lfs-scripts/`, installs
  `mkpkg` as `$LFS/usr/bin/mkpkg`, runs `changingowner`, `kernfs`,
  `creatingdirs` and `createfiles`, then walks `steps/chapter07.order` (a `.sh`
  runs in the chroot, a name without one is built with `mkpkg`), then
  `steps/chapter08.order` and `steps/chapter09.order` through `mkpkg`.
- **Writes** about 121 packages into the target, plus
  `$LFS/sources/lfs-scripts/` and pacman's database under `$LFS/var/lib/pacman`.
- **Check** `chroot "$LFS" /usr/bin/pacman -Q | wc -l` and
  `chroot "$LFS" /usr/bin/pacman -Q sysvinit lfs-bootscripts`.
- **Failure signs** the stage stops at the first failing package; the last
  `==> <name>` line in the output is the one that failed. The mount points are
  unmounted only on success.

### 3 - the rebuild

- **Runs** `_rebuild`: mounts the same paths and runs `steps/chapter08.order`
  again, this time with the target's own gcc instead of the cross compiler.
- **Writes** the same paths as stage 2, overwritten.
- **Check** `chroot "$LFS" /usr/bin/gcc -dumpmachine` prints
  `x86_64-pc-linux-gnu`, not `x86_64-lfs-linux-gnu`.
- **Why it exists** a package built in stage 2 was built by the temporary
  toolchain; the rebuild removes that dependency.

### 4 - the archive

- **Runs** `tar -cJpf` from inside `$LFS` with `--exclude` for `./sources`,
  `./tools`, `./tmp/*`, `./dev/*`, `./sys/*`, `./proc/*`, `./run/*`.
- **Writes** `lfs-rootfs.tar.xz` in the current directory, or the file you name:
  `./bootstrap.sh 4 /path/lfs.tar.xz`.
- **Check** `tar -tJf lfs-rootfs.tar.xz | head` and `du -h lfs-rootfs.tar.xz`.
  Unmount the target first: a mounted `/proc` inside it produces errors and an
  empty `/proc` in the archive.

### kernel

- **Runs** in the chroot: `make defconfig && make && make modules_install`, then
  copies the image, `System.map` and `.config` into `/boot`. When
  `/usr/lib/stormfs/initramfs.sh` exists it runs that too.
- **Writes** `/boot/vmlinuz-<kernel>`, `/boot/System.map-<kernel>`,
  `/boot/config-<kernel>`, and `/boot/initramfs-<kernel>.img` when dracut is
  installed.
- **Check** `ls "$LFS"/boot`, and that the version in the file name is the one
  `KERNEL=` asked for.
- **Note** `KERNEL=7.4.0` is shortened to `7.4`, because kernel.org never names
  the first release of a series `X.Y.0`.

### iso

- **Runs** `sh ../blfs-scripts/iso/mkiso.sh --rootfs "$LFS" [--output <file>]`.
- **Writes** a hybrid BIOS + UEFI image, `blfs-scripts/iso/stormfs-<date>.iso`
  when no name is given.
- **Check** `xorriso -indented -ls -no_rc -boot_image any show_status` must show
  a boot record; the label is `STORMFS`.
- **Needs** `xorriso`, `mksquashfs`, `grub-mkimage` and `mtools` on the host.
  `blfs-scripts/blfs.sh host --install` installs them.

## Chapter 5: the cross toolchain

Five scripts, run by stage 1 in the order of `steps/chapter05.order`.

### binutils-pass1

- **Runs** `mkdir build && cd build && ../configure --prefix=$LFS/tools --with-sysroot=$LFS --target=$LFS_TGT --disable-nls --enable-gprofng=no --disable-werror ... && make && make install`
- **Writes** `$LFS/tools/bin/$LFS_TGT-ld`, `ar`, `as`, `ranlib` and the libraries.
- **Check** `$LFS/tools/bin/$LFS_TGT-ld --version`

### gcc-pass1

- **Runs** unpacks `mpfr`, `gmp` and `mpc` into the gcc tree, patches
  `gcc/config/i386/t-linux64` on x86_64, configures with `--target=$LFS_TGT`
  and `--with-glibc-version=2.44`, then `make && make install`.
- **Writes** `$LFS/tools/bin/$LFS_TGT-gcc` and its internal headers.
- **Check** `$LFS/tools/bin/$LFS_TGT-gcc -v` lists `--with-glibc-version=2.44`

### linux-headers

- **Runs** `make mrproper && make headers`, then deletes every non-`.h` file
  under `usr/include`.
- **Writes** `usr/include/` inside the unpacked kernel tree.
- **Check** `ls linux-*/usr/include/linux/version.h`. The book then copies the
  tree to `$LFS/usr/include`; the script does not (see the gaps at the end).

### glibc

- **Runs** creates the loader links in `$LFS/lib64`, applies
  `glibc-2.44-fhs-1.patch`, writes `configparms` with
  `rootsbindir=/usr/sbin`, configures with `--host=$LFS_TGT`,
  `--with-headers=$LFS/usr/include` and `--enable-kernel=5.10`, then
  `make && make install`.
- **Writes** `$LFS/usr/lib/libc.so.6`, `$LFS/lib64/ld-linux-x86-64.so.2`.
- **Check** `ls "$LFS"/lib64/ld-linux-x86-64.so.2` and
  `ls "$LFS"/usr/lib/libc.so.6`
- **Depends on** `$LFS/usr/include` from `linux-headers`; when that copy is
  missing, configure stops with "C compiler cannot create executables".

### libstdc++

- **Runs** `../libstdc++-v3/configure --host=$LFS_TGT --disable-multilib
  --with-gxx-include-dir=/tools/$LFS_TGT/include/c++/16.2.0`, then
  `make DESTDIR=$LFS install`, then removes the `.la` files.
- **Writes** `$LFS/usr/lib/libstdc++.so.6` and its versioned file.
- **Check** `ls "$LFS"/usr/lib/libstdc++.so.6*`

## Chapter 6: cross compiling temporary tools

Seventeen scripts, in the order of `steps/chapter06.order`. All of them run
`./configure --prefix=/usr --host=$LFS_TGT --build=...` in the unpacked source
directory and end with `make DESTDIR=$LFS install`, so each one writes into
`$LFS/usr`. The notes below give only what differs and the check.

| Step | What it does | Check |
|---|---|---|
| `m4` | patches the `IO_ftrylockfile` glibc breakage away, then builds | `ls "$LFS"/usr/bin/m4` |
| `ncurses` | builds `tic` in a first pass, then installs with `--with-shared --without-normal` | `ls "$LFS"/usr/lib/libncursesw.so.6` |
| `bash` | builds without bash's own malloc and links `/bin/sh` to it | `ls -l "$LFS"/bin/sh` points at `bash` |
| `coreutils` | builds with `--enable-install-program=hostname`, copies `su` to `/tools/bin`, moves `chroot` to `/usr/sbin` | `ls "$LFS"/usr/sbin/chroot` |
| `diffutils` | plain configure and install | `ls "$LFS"/usr/bin/diff` |
| `file` | builds a host `file` first, then uses it as `FILE_COMPILE` | `ls "$LFS"/usr/bin/file`, `ls "$LFS"/usr/lib/libmagic.so` |
| `findutils` | `--localstatedir=/var/lib/locate` | `ls "$LFS"/usr/bin/find` |
| `gawk` | strips `extras` from `Makefile.in` | `ls "$LFS"/usr/bin/gawk` |
| `grep` | plain configure and install | `ls "$LFS"/usr/bin/grep` |
| `gzip` | plain configure and install | `ls "$LFS"/usr/bin/gzip` |
| `make` | `--without-guile` | `ls "$LFS"/usr/bin/make` |
| `patch` | plain configure and install | `ls "$LFS"/usr/bin/patch` |
| `sed` | plain configure and install | `ls "$LFS"/usr/bin/sed` |
| `tar` | plain configure and install | `ls "$LFS"/usr/bin/tar` |
| `xz` | `--disable-static`, `--docdir=/usr/share/doc/xz-5.8.4`, removes `liblzma.la` | `ls "$LFS"/usr/bin/xz` |
| `binutils-pass2` | `--enable-shared --enable-64-bit-bfd`, patches `ltmain.sh` | `ls "$LFS"/usr/bin/ld` |
| `gcc-pass2` | reconfigures with the new glibc, enables the C and C++ front ends, links `cc` to `gcc` | `ls "$LFS"/usr/bin/gcc`, `ls "$LFS"/usr/bin/cc` |

## Chapter 7: entering the chroot

The filesystem steps run from the host against `$LFS`; everything after that
runs inside the chroot, so `/usr` is the target's own `/usr`.

### changingowner

- **Runs** `chown --from lfs -R root:root $LFS/{usr,lib,var,etc,bin,sbin,tools}`
- **Writes** nothing new; changes the owner of the existing tree.
- **Check** `ls -ld "$LFS"/usr` shows `root root`.
- **Known gap** the line in the tree reads
  `chown --from <userinput remap='user'>lfs</userinput>` (see the gaps).

### kernfs

- **Runs** binds `/dev` into the target and mounts `devpts`, `proc`, `sysfs` and
  `run` under it.
- **Writes** the mount points, not files.
- **Check** `mountpoint "$LFS"/proc` says it is a mount point.

### creatingdirs

- **Runs** `mkdir -pv` for the full FHS tree, including `/etc/opt`,
  `/etc/sysconfig`, `/lib/firmware` and `/usr/share/{color,dict,doc,info,...}`.
- **Writes** about a dozen `mkdir -pv` lines of empty directories.
- **Check** `ls -d "$LFS"/usr/share/terminfo "$LFS"/etc/sysconfig`

### createfiles

- **Runs** creates the `/etc/mtab` symlink, `/etc/hosts`, `/etc/passwd`,
  `/etc/group`, and then `exec /usr/bin/bash --login`.
- **Writes** `/etc/mtab`, `/etc/hosts`, `/etc/passwd`, `/etc/group`.
- **Check** `ls -l "$LFS"/etc/mtab` is a symlink to `/proc/self/mounts`.
- **Known gap** the `exec` ends the script, so the `/var/log` files after it
  never run (see the gaps).

### chroot

- **Runs** `chroot "$LFS" /usr/bin/env -i HOME=/root TERM=$TERM PS1=...
  PATH=/usr/bin:/usr/sbin MAKEFLAGS=-j$(nproc) /bin/bash --login`
- **Writes** nothing; it opens a shell in the target.
- **Check** inside it, `echo $PATH` prints `/usr/bin:/usr/sbin`.

### cleanup

- **Runs** removes `/usr/share/{info,man,doc}/*`, deletes every `.la` file and
  removes `/tools`, then calls `exit` before the unmount and archive commands.
- **Writes** nothing; it deletes.
- **Check** `ls /tools` fails inside the chroot.
- **Note** the `exit` means the `umount` and `tar` lines below it do not run;
  unmount from the host when you need them.

The thirty-three steps that follow come from `steps/chapter07.order`. Each one
runs inside the chroot, builds with the target's own compiler and installs
without `DESTDIR`, so it writes directly to `/usr`.

| Step | What it builds | Check |
|---|---|---|
| `gettext` | the three tools the book copies: `msgfmt`, `msgmerge`, `xgettext` | `command -v msgfmt` |
| `bison` | `--docdir=/usr/share/doc/bison-3.8.2` | `bison --version` |
| `perl` | `Configure -des` with `useshrplib`, libraries under `/usr/lib/perl5/5.44` | `perl -V:version` |
| `python` | `--enable-shared --without-ensurepip` | `python3 --version` |
| `texinfo` | plain configure and install | `command -v makeinfo` |
| `util-linux` | `--libdir=/usr/lib --runstatedir=/run`, most login programs disabled | `command -v mount` |
| `bzip2` | the shared library `libbz2.so.1.0.8` plus the tools | `ls /usr/lib/libbz2.so.1.0.8` |
| `libgpg-error` | the error-code library for gnupg | `pkg-config --modversion gpg-error` |
| `libassuan` | the IPC library, with its HTML docs | `pkg-config --modversion libassuan` |
| `npth` | the non-preemptive thread library | `pkg-config --modversion npth` |
| `libgcrypt` | the crypto library used by gnupg and pacman | `pkg-config --modversion libgcrypt` |
| `libksba` | the X.509 library | `pkg-config --modversion ksba` |
| `libtasn1` | ASN.1 parsing | `pkg-config --modversion libtasn1` |
| `libffi` | the foreign function interface, host triple `x86-64` | `pkg-config --modversion libffi` |
| `zlib` | removes `libz.a` after install | `ls /usr/lib/libz.so.1` |
| `openssl` | `./config --prefix=/usr --openssldir=/etc/ssl --libdir=lib shared zlib-dynamic` | `openssl version` |
| `gmp` | with `--enable-cxx`, patched `libtool` | `pkg-config --modversion gmp` |
| `nettle` | `--disable-static`, fixes the mode of `libhogweed.so` | `pkg-config --modversion nettle` |
| `libarchive` | `bsdunzip` linked as `/usr/bin/unzip` | `command -v bsdtar` |
| `sqlite` | `--enable-fts{4,5}` and the four `SQLITE_*` defines | `ls /usr/lib/libsqlite3.so` |
| `expat` | `--disable-static` | `pkg-config --modversion expat` |
| `pkgconf` | links `pkgconf` as `/usr/bin/pkg-config` | `pkg-config --version` |
| `wheel` | `pip3 wheel` then `pip3 install --no-index` | `python3 -m wheel version` |
| `setuptools` | same pattern | `python3 -c 'import setuptools'` |
| `pip` | `python3 -m build` then `python3 -m installer` | `python3 -m pip --version` |
| `libcap` | `make prefix=/usr lib=lib` | `ls /usr/lib/libcap.so` |
| `fakeroot` | `--with-ipc=sysv`, drops `doc` from `SUBDIRS` | `fakeroot --version` |
| `ninja` | patches `src/ninja.cc` for `NINJAJOBS`, then bootstraps with python3 | `ninja --version` |
| `meson` | `pip3 wheel` of the meson tree | `meson --version` |
| `curl` | `--with-openssl --with-ca-path=/etc/ssl/certs` | `curl --version` |
| `shadow` | patches `Makefile.in` and `login.defs`, `touch /usr/bin/passwd` | `ls -l /usr/bin/passwd` |
| `pacman` | `meson --prefix=/usr --buildtype=plain -Dscriptlet-shell=/usr/bin/bash -Dldconfig=/usr/bin/ldconfig` | `pacman --version` |
| `pacman-contrib` | `./autogen.sh`, `--disable-doc`, removes `/usr/lib/systemd` | `command -v repo-add` |

Three names in the order file have no step script and are built with `mkpkg`
instead: `tcl`, `expect` and `dejagnu`. The driver prints
`==> <name>` and runs `mkpkg /sources/lfs-scripts/pkgs/<name>`.

### python-2nd

- **Runs** a second configure of Python with `--enable-optimizations
  --with-system-expat --with-system-ffi`, then `make install`, then writes
  `/etc/pip.conf`.
- **Writes** a faster `python3` and `/etc/pip.conf`.
- **Check** `python3 -c 'import sys; print(sys.flags.optimize)'`
- **Note** this script is not in `steps/chapter07.order`; run it by hand when
  you want the optimised interpreter.

## Chapters 8 and 9: the package list

Chapter 8 and 9 are not step scripts. They are two order files, and each line
is a PKGBUILD built with `mkpkg`.

| File | Lines | Built as |
|---|---|---|
| `steps/chapter08.order` | 120 | `mkpkg /sources/lfs-scripts/pkgs/<name>` |
| `steps/chapter09.order` | 2 (`udev`, `lfs-bootscripts`) | the same |

`mkpkg` runs `makepkg` as the unprivileged `pacman` user, adds the result to
`/srv/pacman/repos/lfs` with `repo-add`, and installs it with `pacman -S`.
Every package therefore appears in `pacman -Q`, and `pacman -Qo <file>` names
its owner.

A chapter 8 PKGBUILD has the usual arrays. `pkgs/sysvinit/PKGBUILD` is a short
example: `depends=('glibc' 'rootfs')`, `makedepends=(...)`, a patch in the
`source=()` array, then `prepare()` applies it, `build()` runs `make` and
`package()` runs `make ROOT="$pkgdir" install`. `backup=('etc/inittab')` keeps
a local `inittab` when the package is upgraded.

`pkgs/lfs-bootscripts/PKGBUILD` is the shortest: `arch=('any')`, one tarball,
and `package()` runs `make DESTDIR="$pkgdir" install`.

Recipes worth reading before a build:

- `glibc`, `udev`, `cracklib`, `libpwquality`, `make-ca`, `sgml-common`,
  `docbook-xml`, `docbook-xsl-nons` set `install=` to a `.install` script, and
  no such file exists in the tree (see the gaps).
- `gcc` is not the book's split PKGBUILD: it builds the C and C++ front ends,
  with multilib only when `LFS_MULTILIB=1`.
- `pacman` and `pacman-contrib` are the two packages that make the rest
  installable, so they must stay in the order they have.

## Known gaps in lfs-scripts

Five defects were found while writing these notes. They are in the tree, not in
the book, and the chapters that use them repeat the warning at the point where
it matters.

1. **`steps/chapter05/linux-headers.sh` does not install the headers.** The
   script runs `make headers` and deletes the non-`.h` files, and stops there.
   The book copies the result to `$LFS/usr/include`, and the next step,
   `glibc`, configures with `--with-headers=$LFS/usr/include`. On a fresh
   target that directory does not exist.

2. **`steps/chapter06/gcc-pass2.sh` line 5 is `patch -Np1 -i ../`.** The patch
   file name is missing, so the step stops at once with "can't find file to
   patch" (or an empty argument error).

3. **`steps/chapter07/changingowner.sh` contains markup instead of a user
   name.** Both `chown` lines read
   `chown --from <userinput remap='user'>lfs</userinput> -R root:root ...`.
   That is XML from the book, not a shell word, so the command fails.

4. **`steps/chapter07/createfiles.sh` ends before its last four commands.** The
   line `exec /usr/bin/bash --login` replaces the shell, so the four
   `/var/log/{btmp,lastlog,faillog,wtmp}` commands below it never run.

5. **Eight PKGBUILDs name a `.install` file that does not exist.** `glibc`,
   `udev`, `cracklib`, `libpwquality`, `make-ca`, `sgml-common`,
   `docbook-xml` and `docbook-xsl-nons` set `install=<name>.install`, and
   `lfs-scripts/pkgs` contains no `.install` file at all. `makepkg` stops with
   "install file not found" when it reaches one of them.

Each gap has the same shape: the book's text was copied into a script, and one
part of the text did not survive the copy. Fix the script, not the book.
