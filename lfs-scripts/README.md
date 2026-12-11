# lfs-scripts

Scripts to build a Linux From Scratch base system that is managed by
**pacman** and starts with **SysVinit**.

This is [emmett1/lfs-scripts](https://github.com/emmett1/lfs-scripts), adapted to
follow this book instead of the stock LFS book:

<https://linuxfromscratch.org/~dj/lfs-pacman-sysv-2025-03-26/>

The book is *Linux From Scratch (w/Pacman)*, version r12.3, SysVinit edition.
It changes the stock book in two ways: every package in chapter 8 is built as a
PKGBUILD, added to a local pacman repository and installed with `pacman`, and
the system boots with SysVinit plus the LFS bootscripts (chapter 9).

Package versions are taken from the current **LFS development book
(r13.1-42)**, not from the March 2025 book. The recipes themselves are the
book's own PKGBUILDs; only the version, URL and checksum entities were
replaced with the development values.

## Kernel

The default kernel is **7.4-rc6**. There is no 7.4.0 tarball yet: mainline is
7.4-rc6 and the newest stable release is 7.3.8. Release candidates come from
`https://git.kernel.org/torvalds/t/` as `.tar.gz` (the `v7.x/testing/` path on
kernel.org no longer exists), releases come from
`https://www.kernel.org/pub/linux/kernel/v7.x/` as `.tar.xz`. Set `KERNEL=` to
another version: `KERNEL=7.3.8` for stable, and `KERNEL=7.4.0` once 7.4 is
tagged.

### The seed configuration

`files/kernel-config-x86_64` is the kernel config the stage uses. It comes from
the `gentoo-kernel-bin` 7.3.4 config, which covers the hardware a desktop needs
(Wi-Fi, GPU, audio, USB, filesystems, containers), and it is made generic:

* `CONFIG_LOCALVERSION=""`, so `uname -r` is `7.4-rc6` and not
  `7.4-rc6-gentoo-dist-bin`
* `CONFIG_DEFAULT_HOSTNAME="(none)"`; the base sets the hostname in
  `/etc/hostname`
* no `CONFIG_GENTOO_*` symbols and no `/var/tmp/portage` path for
  `CONFIG_MODULE_SIG_KEY` (it points at `certs/signing_key.pem`)
* no compiler string: `make olddefconfig` writes the one from the compiler that
  builds the kernel in the target

`make olddefconfig` adapts the file to whatever `KERNEL=` selects, so one file
serves a release candidate and a release. Verified in a Gentoo container for
7.4-rc6 and 7.3.8: `olddefconfig`, `prepare` and `modules_prepare` pass, no
`CONFIG_GENTOO` symbol survives and the local version stays empty.

## Menu

`lfs.sh` is the front end: a `dialog` menu (or `whiptail`, or a numbered list
when neither is installed) for every stage, plus a status screen.

```sh
./lfs.sh            # menu
./lfs.sh status     # what is done, without the menu
./lfs.sh kernel     # any stage passes straight through to bootstrap.sh
```

The status screen shows the target, the kernel, whether the disk is mounted,
the layout, the number of downloaded sources, the lfs user, the toolchain, the
base system, the installed kernel and whether `grub.cfg` exists. Set
`TUI=plain` to force the numbered list, which is what an ssh session with no
`dialog` gets anyway.

The bootloader entry opens a second menu, because the GRUB install has options:

| Entry | What it runs |
|---|---|
| auto | `boot`: EFI when `$LFS/boot/efi` is mounted, BIOS otherwise |
| dry | `boot --dry-run`: prints the fstab and the commands, writes nothing |
| efi | `boot --efi`: forces `x86_64-efi` into `/boot/efi` |
| bios | `boot --bios --disk <dev>`: asks for the disk, then writes `i386-pc` |

The menu also has `config` (the system files) and `restore` (unpack an archive
into the target and carry on from there).

`./lfs.sh boot --dry-run` and `./lfs.sh boot --efi` work without the menu: any
args after the stage name go to `bootstrap.sh`.

Stage-by-stage notes — what each stage needs, writes and skips — are in
[STAGES.md](STAGES.md).

## Layout

| Path | Contents |
|---|---|
| `bootstrap.sh` | driver: host, disk, umount, sources, toolchain, base system, rebuild, archive, kernel, ISO |
| `lfs.sh` | menu front end for the stages, and `lfs.sh status` |
| `lib/tui.sh` | the `dialog` / `whiptail` helpers, with a plain-text fallback |
| `lib/common.sh` | the plumbing the driver sources: paths, messages, network, download, chroot and mount helpers |
| `deps.sh` | the host tools the base needs; names come from `../scripts/host-deps.sh` |
| `disk.sh` | partitions and formats a disk, then mounts it at `$LFS` (ERASES the disk) |
| `layout.sh` | creates the FHS directory tree at `$LFS` (root; idempotent) |
| `../scripts/net.sh` | the download retries, resume and Wi-Fi recovery used by all three trees |
| `steps/chapter05`, `steps/chapter06` | the book's commands for the temporary toolchain |
| `steps/chapter07` | the book's commands for the chroot and the temporary tools |
| `steps/*.order` | the order the book installs the packages in |
| `pkgs/<name>/PKGBUILD` | the book's PKGBUILD for every chapter 7, 8 and 9 package |
| `files/mkpkg` | build one PKGBUILD as the `pacman` user, add it to the local repo, install it |
| `files/pacman.conf` | `/etc/pacman.conf`, repository `[lfs]` at `/srv/pacman/repos/lfs` |
| `files/makepkg.conf` | `/etc/makepkg.conf` from the book |
| `files/sources.list` | every source and patch of the book, with checksums |

There is no `ports/` tree any more. The original repository built packages with
CRUX `pkgutils` and `prt-get`; this book uses `makepkg` and `pacman`, so the
port recipes were replaced by the book's PKGBUILDs.

## Use

```sh
# 1. Host tools for the base build (any distribution; nothing is installed
#    without --install)
./bootstrap.sh host

# 2. Partition, format and mount a disk.  This ERASES the disk; read the plan
#    first.  GPT with a 512 MiB EFI partition; add --bios for an MBR layout.
sudo ./bootstrap.sh disk /dev/sdX --dry-run
sudo ./bootstrap.sh disk /dev/sdX

# 2b. The FHS directory tree at $LFS (root).  A freshly formatted partition is
#     empty; this is the mkdir tree of LFS chapter 7, done on the host.
sudo ./bootstrap.sh layout

# 2c. Optional: the network the downloads use.  Turns Wi-Fi power saving off,
#     which is what makes a Broadcom wl link stall, and waits for the link.
./bootstrap.sh net

# 3. Set the target and download every source
#    (the disk stage already mounted it)
export LFS=/mnt/lfs
./bootstrap.sh sources

# 4. The lfs user of the book's chapter 4. It owns $LFS/sources and
#    $LFS/tools, and stage 1 builds as it. Stage 1 creates it too if missing.
sudo ./bootstrap.sh user

# 5. Temporary toolchain (as lfs; root switches to it)
sudo ./bootstrap.sh 1

# 6. Base system (root, runs the chroot and pacman)
sudo ./bootstrap.sh 2

# 7. Optional: rebuild the base system with its own toolchain
sudo ./bootstrap.sh 3

# 8. Archive the result
./bootstrap.sh 4 lfs-rootfs.tar.xz

# 9. Kernel
sudo ./bootstrap.sh kernel

# 10. System files: /etc/hostname, hosts, shells, /etc/sysconfig/network and
#     /etc/inittab (the last only when the LFS bootscripts are installed).
sudo ./bootstrap.sh config --hostname stormfs

# 11. Bootloader: /etc/fstab, GRUB and grub.cfg.  EFI when $LFS/boot/efi is
#     mounted, BIOS otherwise.  --dry-run prints the plan first.  An existing
#     /etc/fstab is kept unless --force-fstab is given.
sudo ./bootstrap.sh boot --dry-run
sudo ./bootstrap.sh boot

# 12. Optional: hybrid BIOS/UEFI install ISO from the finished system
sudo ./bootstrap.sh iso stormfs.iso

# 13. When you are done with the partition
sudo ./bootstrap.sh umount
```

### One command for the base install

`install` runs the steps from a mounted, empty target to a machine that boots:
layout, the `lfs` user, the sources, the toolchain as `lfs`, the base system,
the kernel, then `/etc/fstab` and GRUB. It stops at the first stage that
fails, and it is for an unattended run: it asks nothing.

```sh
sudo ./bootstrap.sh install      # or ./lfs.sh install from the menu
```

Stages 1, 2 and 3 show each package as it builds: the output goes to the
screen and to `$LFS/sources/logs/<package>.log`. A package that writes nothing
for `HANG_MIN` minutes (default 20) gets a warning, and `STEP_TIMEOUT=<minutes>`
makes `timeout` stop it. A failed package prints the last 20 lines of its log,
names the status and says how to resume.

Stage 1 as root first runs `layout.sh` when the target has no FHS tree, then
hands `usr/`, `lib/`, `lib64/`, `bin/`, `sbin/`, `etc/` and `var/` to the `lfs`
user, because chapters 5 and 6 install into the target as that user. `_base`
chowns those paths back to `root:root` before the chroot.

`bootstrap.sh 1 <pkg>`, `2 <pkg>` or `3 <pkg>` builds that one package and
nothing else.

Every finished step leaves a small marker in `$LFS/sources/state/<stage>/`
with the checksum of its script or PKGBUILD. A stage that stops and runs again
skips the steps that already finished (`AUTORESUME=0` builds them again), and
a step whose file changed is built again. `KEEP_GOING=1` goes on to the next
package after a failure and lists what did not finish at the end.

A step that already ran leaves its `build` directory behind, and
its `mkdir -v build` would fail on a re-run; the failed directory is removed
first and the removal is printed.

It does not partition a disk: that stays manual, because the device and the
layout depend on the machine. It writes the system files too, and it asks once
before it installs GRUB, because that writes the boot sector and NVRAM. Answer
`n` and it skips the bootloader; run `./bootstrap.sh boot` later. With
`--archive` it starts from that archive instead of building.

### Restoring an archive instead of building

Stage 4 writes `lfs-rootfs.tar.xz`. To use it, unpack it into a mounted, empty
target and carry on from there:

```sh
sudo ./bootstrap.sh restore lfs-rootfs.tar.xz
```

It refuses a target that holds anything other than `sources/`, `lost+found/`
and the mount points, unless you pass a way forward: `--clean` removes the
leftovers of an aborted build (`tools/`, `usr/`, `etc/`, an empty `boot/` and
the like) and prints every path it removes; `--force` unpacks over them.
`sources/`, `lost+found/`, the mount points and a `boot/` that holds a kernel
are never removed. `.tar.xz`, `.tar.gz`, `.tar.bz2`, `.tar.zst` and `.tar` are
understood. After a restore, run `config`, `kernel`
if the archive has no kernel, then `boot`.

`install` can do that for you, and it is the short path when you already have
an archive:

```sh
sudo ./bootstrap.sh install --archive lfs-rootfs.tar.xz
```

That restores the archive with `--clean`, so a disk where stage 1 was aborted
(the Dell holds `tools/`, an empty `boot/` and `sources/` right now) works
without you emptying it by hand, finishes chapter 9 (`udev` and the
bootscripts),
builds the kernel only when `/boot` has none, writes the system files, then
asks before it runs GRUB. It skips the toolchain and the base build.

Chapter 9 alone is the `9` stage ("chap9"): udev, the bootscripts and the
files `config.sh` writes. A package already in the target's pacman database
is skipped, so a restore does not rebuild udev (chapter 8 has it); the
bootscripts are still built. The menu has the same entry.

`bootstrap.sh iso` runs `../blfs-scripts/iso/mkiso.sh` with `LFS` as the
rootfs. Without a file name it writes `blfs-scripts/iso/stormfs-YYYYMMDD.iso`.
The host needs `xorriso`, `mksquashfs`, `grub-mkimage` and `mtools`; `blfs.sh
host --install` installs them. The ISO steps are recorded, so a second run
continues where the first one stopped.

Stage 2 copies `steps/`, `pkgs/` and `files/` into `$LFS/sources/lfs-scripts/`
and installs `mkpkg` as `/usr/bin/mkpkg`. Every package is built with

```sh
mkpkg /sources/lfs-scripts/pkgs/<name>
```

which runs `makepkg` as the unprivileged `pacman` user, adds the package to
`/srv/pacman/repos/lfs` with `repo-add`, and installs it with `pacman -S`.

## Multilib

The default build is 64-bit only. For a system that can also run 32-bit code
(the `blfs-scripts` lib32 packages and the NVIDIA 32-bit libraries need this),
build gcc with multilib support:

```sh
LFS_MULTILIB=1 sudo -E ./bootstrap.sh 2
```

`LFS_MULTILIB=1` changes the gcc recipe to
`--enable-multilib --with-multilib-list=m32,m64`, so `make install` also
installs the 32-bit libgcc and startup files. Test it in the finished system
with:

```sh
gcc -m32 -print-libgcc-file-name
```

That prints a path under `/usr/lib/gcc/.../32/` when the build is multilib.
The 32-bit C library itself is not part of the LFS book: `blfs-scripts` adds
`pkgs/lib32-glibc` (a second glibc pass into `/usr/lib32`).

## wget in the base

The book leaves `wget` to BLFS, but stage 2 runs `makepkg` inside the target, so
the base system needs a downloader of its own. `wget` is built in chapter 8,
right after `curl`. Until then, `/etc/makepkg.conf` points `DLAGENTS` at
`/usr/bin/fetch`: `files/fetch` runs `wget` when the target has it and `curl`
before that, so a chapter 7 download does not fail on a missing binary. A
source that is a local file, such as `pacman.conf` or `makepkg.conf`, is copied
with `cp`.

The same file sets `SRCDEST=/sources`, so `makepkg` uses the tarballs that
`./bootstrap.sh sources` already put there instead of downloading them again.
Every download of this tree uses wget first: the driver on the host, `mkpkg` in
the target, and the ISO scripts.

Not verified: the `wget` recipe was never built. It follows the book's
`configure` line, and its hashes were computed from the file at `ftp.gnu.org`.

## SysVinit, not runit

The original repository used runit and `/etc/sv` service links. This tree
follows the book:

* `sysvinit` supplies `/sbin/init`, `shutdown`, `reboot`, `halt`, `telinit`.
* `lfs-bootscripts` supplies `/etc/rc.d/init.d/*` and `/etc/rc.d/rc*.d/`.
* `/etc/inittab` and `/etc/sysconfig/rc.site` come from the book (chapters 9.2
  and 9.4).
* Start and stop services with `service <name> start|stop`, or use the
  `/etc/rc.d/init.d/<name>` scripts directly. There is no `/etc/sv` and no
  `runsvdir`.

After the first boot, finish the book's chapters 9 and 10: `/etc/inittab`,
`/etc/fstab`, the network configuration in `/etc/sysconfig/`, and GRUB.

## Book bugs that this tree repairs

The book's PKGBUILDs contain typing errors that stop `makepkg`. These edits are
the only places where this tree does not copy the book text:

* `depends(` and `source(` without `=` (asciidoc, curl, flit-core, gnupg,
  libnsl)
* missing `{` in `prepare()` / `build()` (fakeroot, libusb, pacman, perl)
* missing quote or parenthesis in arrays (coreutils, libgcrypt, libksba,
  libtasn1, nettle, sed, sgml-common)
* `cp / mv / pip3` lines with an unterminated string (asciidoc, fakeroot, udev,
  gettext)
* a missing `esac` in `libffi`

Every PKGBUILD now passes `bash -n`, and every step script passes `sh -n`.

Four source URLs in the book no longer serve the file. They are repointed to
hosts that do, and every download was checked:

* `pacman-7.0.0.tar.xz`: `sources.archlinux.org` returns 404, so it now comes
  from the GitLab release asset of the same version. The file is identical
  (md5 `e17ef35f24ad3b3dd3f8ee963554ba37`).
* `docbook-xml-4.5.zip`: `docbook.org` returns 404; the copy at
  `oasis-open.org` has the same md5 that the book lists.
* `lfs-bootscripts-20250827.tar.xz`: the `12.3-rc0` path does not exist; the
  file is served from `downloads/development/`.
* the 31 GNU files: `ftpmirror.gnu.org` redirects to a mirror that accepts the
  connection and then stalls (autoconf and bash hung at `mirror.techrich.hk`),
  so they are fetched from `ftp.gnu.org/gnu/` instead. All 31 URLs answer 200,
  and autoconf and bash still match the md5 of `sources.list`.

One checksum in the book is out of date. IANA re-released `tzcode2026f.tar.gz`
after the book's value was recorded, so the old md5 stopped matching a file that
is otherwise correct (the archive still reports version `2026f` and passes
`gzip -t`). `sources.list` and `pkgs/tzdata/PKGBUILD` carry the new one,
`a11a30fa84007aa2f7b2c9758df25c91`, checked against the IANA URL. `tzdata2026f`
is unchanged.

## What is not verified

The tree has never been built end to end. A full build takes hours and needs
root and a spare partition, so the following are still unproven:

* that every recipe builds against the development versions (some build
  functions may need edits when upstream changes configure options)
* that the package order in chapter 8 is complete for a first install
* that `disk.sh` produces a bootable layout on a real disk. It writes the same
  `sgdisk`, `mkfs` and `mount` commands the book gives, but it was never run
  against a device: this machine has no spare disk. Use `--dry-run` first, and
  keep a backup of anything on the disk.
* that every download still matches its checksum. The `fakeroot` source is a
  GitLab-generated archive, so its bytes can change when the project is
  re-tagged; it is pinned to the `upstream/1.37.1` tag and its md5
  (`16eb6777...`) was verified against that URL on 2026-12-11.
* that the kernel builds with the seed config. The kernel stage copies
  `files/kernel-config-x86_64` into the tree and runs `make olddefconfig`, which
  passed `prepare` and `modules_prepare` for 7.4-rc6 and 7.3.8 in a container.
  A full `make` was not run; if you need a driver it leaves out, run
  `make menuconfig` in `/usr/src/linux` before the kernel stage

The `gcc` recipe is not the Arch split-package PKGBUILD that the book ships.
That one calls `sudo`, needs a previous gcc, and builds every language front
end. The recipe here builds the C and C++ front ends only, as the LFS book
describes, and runs as the unprivileged `pacman` user with no extra sources.
