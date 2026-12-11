# Stage notes

What each stage of `bootstrap.sh` does, what it needs, and what it leaves
behind. `lfs.sh` runs the same stages from a menu.

Every stage can run on its own. The stages are not recorded in a state file,
so a re-run repeats the work; what makes a second run cheap is that downloads,
unpacked trees and already-installed packages are skipped (see
[Re-running a stage](#re-running-a-stage)).

## At a glance

| Stage | Runs as | Needs | Writes |
|---|---|---|---|
| `host` | you | nothing | nothing (`--install` installs host tools) |
| `disk <dev>` | root | an empty disk | partitions, filesystems, mounts at `$LFS` |
| `umount` | root | a mounted target | nothing |
| `layout` | root | a mounted target | the FHS tree in `$LFS` |
| `net` | you | nothing | nothing |
| `sources` | you | network, `$LFS` | `$LFS/sources` |
| `user` | root | a mounted target | the `lfs` group and user |
| `install` | root | a mounted, empty target | the whole base system |
| `1` | lfs (root switches) | sources, the `lfs` user | `$LFS/tools` |
| `2` | root | sources, layout | the base system in `$LFS` |
| `3` | root | a finished base | chapter 8 again, rebuilt |
| `4` | you | a finished base | `lfs-rootfs.tar.xz` |
| `kernel` | root | sources, a vendored `.config` or the seed file | `/boot/vmlinuz-<version>` |
| `chap9` | root | a built base | udev, the bootscripts and the system files |
| `config` | root | a built base | `/etc/inittab`, hostname, hosts, shells, network |
| `restore` | root | a mounted, empty target and an archive | the unpacked base system |
| `boot` | root | a built base, a kernel, a mounted ESP for EFI | `/etc/fstab`, `/boot/grub/grub.cfg`, the boot code |
| `iso` | root | a finished system, `blfs-scripts/iso` | the ISO file |

`$LFS` defaults to `/mnt/lfs` and `$KERNEL` to `7.4-rc6`.

## host

`. deps.sh; deps_report; deps_check "$@"`. Lists the host tools the book needs
(`gcc`, `make`, `bison`, `gawk`, `texinfo`, `patch`, `xz`, …), shows what is
missing and stops if it is needed before stage 1. `--install` installs them
with the host package manager, and is the only stage that changes the host.

## disk, umount, layout

`disk.sh <device>` writes a GPT with a 512 MiB EFI partition and one root
partition, formats them, and mounts them at `$LFS`. `--bios` gives an MBR
layout instead, `--dry-run` prints the commands, `--yes` skips the prompt.
It erases the device. `umount` unmounts `$LFS/boot/efi` and `$LFS`.

`layout.sh` creates the directory tree of LFS chapter 7 on the host: `/usr`,
`/etc`, `/var`, `/run`, `/tools`, the symlinks and the permissions (`/root`
0750, `/tmp` 1777). It is idempotent and needs root because of those modes.

## net

`net_prepare` turns Wi-Fi power saving off, which is what makes a Broadcom `wl`
link stall mid-download, and waits for a link. `net_summary` prints the
address, route and DNS. Both come from `../scripts/net.sh`, the same file the
other two trees use.

## sources

Reads `files/sources.list`, three columns: `md5  file  url`. It fills
`$LFS/sources` and checks each md5 before moving on. A file that already exists
is skipped, so a re-run only fetches what is missing. It then fetches the
kernel tarball for `$KERNEL` (a `.tar.gz` from git.kernel.org for a release
candidate, a `.tar.xz` from kernel.org for a release).

A checksum failure stops the stage with `md5 mismatch: <file>` and names the
file. Replace the checksum only after you have looked at the file, and note
where the new one came from: `fakeroot` is a GitLab-generated archive, so its
bytes changed once already and the URL now names a tag, not a branch.

## user

The book's chapter 4: `groupadd lfs`, then
`useradd -s /bin/bash -g lfs -m -k /dev/null lfs`, so the user gets a home and
no skeleton files. It then gives `lfs:lfs` to `$LFS/sources` and `$LFS/tools`,
which are the only two trees the toolchain reads and writes.

Chapter 5 and 6 of the book run as this user, so a mistake in the temporary
toolchain cannot damage the host. Stage 1 runs as `lfs` too: as root it creates
the user and switches, so the `user` stage is for setting it up earlier or for
checking it with `id lfs`.

## 1 — temporary toolchain

Runs as the `lfs` user and writes to `$LFS/tools`. As root the stage first
creates the user (the same steps as the `user` stage), then runs every build
step through `su lfs`; as `lfs` it runs in place. Any other user gets an error
that names the `user` stage.

Each step runs with `$LFS`, `$LFS_TGT`, `$MAKEFLAGS` and a `PATH` that starts
with `$LFS/tools/bin`. The tarball is unpacked as `lfs` as well, so the whole
build tree belongs to that user. For every name in
`steps/chapter05.order` and `steps/chapter06.order` it unpacks the tarball and
runs `steps/<chapter>/<name>.sh` inside the unpacked tree, with `$LFS_TGT`
set to `x86_64-lfs-linux-gnu`. The two passes of binutils and gcc are separate
order entries (`binutils-pass1`, `binutils-pass2`, `gcc-pass1`, `gcc-pass2`),
so the script names, not the package names, decide which pass runs.

A name whose tarball has no archive in `$LFS/sources` is skipped with a message
instead of stopping the stage.

## 2 — base system

Runs as root. In order:

1. `_mountfs` binds `/dev`, mounts `proc`, `sysfs` and a `tmpfs` on `$LFS/run`.
2. `_seed_target` copies `steps/`, `pkgs/` and `files/` to
   `$LFS/sources/lfs-scripts`, and installs `mkpkg` and `fetch` into
   `$LFS/usr/bin`. Everything after this reads the copy inside the target.
3. Chapter 7 filesystem steps (`changingowner`, `kernfs`, `creatingdirs`,
   `createfiles`) run on the host, in `$LFS/sources`, because the chroot does
   not exist yet.
4. The rest of `steps/chapter07.order` runs in the chroot. A name with no
   `steps/chapter07/<name>.sh` is built from `pkgs/<name>/PKGBUILD` with
   `mkpkg`; this is how pacman itself gets installed.
5. `steps/chapter08.order` and then `steps/chapter09.order` run entirely through
   `mkpkg`: each package is built as the `pacman` user, packed, added to the
   local repository and installed with pacman.
6. `_umountfs`.

`mkpkg` is the only build path from chapter 8 on. A PKGBUILD that fails leaves
the stage stopped at that package, and the log names the package.

## 3 — rebuild

Runs `steps/chapter08.order` again in the chroot, now with the system's own
toolchain. Optional, and the slowest stage. It is the check that the base can
rebuild itself; nothing in the tree needs it to boot.

## 4 — compress

`tar -cvJpf <out>` of `$LFS` minus `sources`, `tools`, `tmp`, `dev`, `sys`,
`proc` and `run`. Default output is `./lfs-rootfs.tar.xz`; `XZ_DEFAULTS=-T0`
uses every core. The archive is for keeping or moving the base, not for
booting.

## kernel

Downloads and unpacks the kernel, mounts the target and runs, in the chroot:

```sh
cp /sources/lfs-scripts/files/kernel-config-x86_64 .config   # only when .config is absent
make olddefconfig
make
make modules_install
cp arch/x86/boot/bzImage /boot/vmlinuz-<version>
cp System.map /boot/System.map-<version>
cp .config /boot/config-<version>
```

If `/sources/<tree>/.config` already exists, the stage keeps it and only runs
`olddefconfig`, so a `make menuconfig` you did by hand survives. If the seed
file is missing (kernel stage before stage 2), it falls back to
`make defconfig`.

When `$LFS/usr/lib/stormfs/initramfs.sh` exists, the stage runs it after the
kernel. In a bare base system it does not exist; build the initramfs later with
`blfs.sh initramfs`.

## install

One command for a mounted, empty target: `layout` (only when `$LFS/usr/bin` is
missing), `user`, `sources`, `1`, `2`, `kernel`, `config`, then a question
before `boot --yes`. It stops at the first stage that fails. It does not
partition a disk, and `n` at the question skips the bootloader.

`install --archive FILE` starts from that archive instead: `restore --clean`,
`chap9`,
`kernel` only when `/boot` has no `vmlinuz-*`, `config`, then the same question
about GRUB. It does not touch the toolchain or the base build.

## stage 1 (`1`), and one package of it

Before the first package, `_make_lfs_user` hands `usr/`, `lib/`, `lib64/`,
`bin/`, `sbin/`, `etc/` and `var/` to `lfs`. Chapters 5 and 6 install into the
target as `lfs` (glibc into `/usr`, the loader links into `/lib64`, `/bin/sh`
into `/bin`), so without that handover the steps stop at the first write:
`ln: failed to create symbolic link '/mnt/lfs/lib64': Permission denied`.
`layout.sh` creates `lib64/` for the same reason. `_base` chowns those paths
back to `root:root` before the chroot, which is the book's `changingowner`
step (the generated chapter 7 order skips it).

For every name in `steps/chapter05.order` and `chapter06.order`: unpack as
`lfs`, then run the step as `lfs` with

```sh
set +e; { sh step 2>&1; echo "__EXIT__ $?"; } | tee $LFS/sources/logs/<name>.log; set -e
```

So the build is on screen and in the log. `tee` exits 0 whatever the step
says, so the marker line carries the real status; `set +e` around the pipeline
is what lets the marker be written at all. A status other than 0 prints the
last 20 lines and stops the stage with the resume command.

`LFS_ONE=<package> ./bootstrap.sh 1` runs that one step. A `_watch` in the
background reports a log that stops growing after `HANG_MIN` minutes (default
20) and warns at that point; `STEP_TIMEOUT=<minutes>` wraps the step in
`timeout` and fails the stage when it runs that long.

Before a step runs, `_reset_step_dirs` removes the directories its own
`mkdir -v build` line creates (`build`, `build-*`, `_build`). Without that, a
re-run stops at `mkdir: cannot create directory 'build': File exists`, which
is what binutils-pass1 did after the first attempt. It prints each removal and
touches no other directory.

### The limits.h that m4 needs

`gcc-pass1` ends with the book's `cat gcc/limitx.h gcc/glimits.h gcc/limity.h`
line, which writes the full `include/limits.h` for the cross gcc. LFS 10.0 to
11.3 also ran `install-tools/mkheaders` after glibc; the book dropped it in
12.0, and it must not run: it writes a small `include-fixed/limits.h`, which is
searched before the system header, so `MB_LEN_MAX` becomes 1 and the first
chapter 6 package (m4) stops with

```
/mnt/lfs/usr/include/bits/stdlib.h:98:3: error: #error "Assumed value of MB_LEN_MAX wrong"
```

`glibc.sh` no longer calls `mkheaders` and removes
`$LFS/tools/lib/gcc/$LFS_TGT/*/include-fixed/limits.h`, and stage 1 as root
removes the same file at the start, so an existing target is repaired without
building glibc again. The check with the cross gcc:

```sh
printf '#include <limits.h>\nMB_LEN_MAX\n' | $LFS/tools/bin/$LFS_TGT-gcc -E -xc -
```

must print 16, not 1.

## stages 2 and 3

Both build PKGBUILDs through `mkpkg`, so they get the same treatment from
`_run_pkg`: the output on screen and in `$LFS/sources/logs/<package>.log`,
the `__EXIT__` marker for the real status, the last 20 lines on failure, and
`2 <pkg>` / `3 <pkg>` to build one package again. `mkpkg` deletes its own
build tree (`/sources/<package>`), so only stages 1 and the plain chapter 7
steps need `_reset_step_dirs`.

## chap9 (the `9` stage)

Downloads nothing and builds the packages of `steps/chapter09.order`, `udev`
and `lfs-bootscripts`, in the chroot with `mkpkg`, then runs `config`.

A package that is already in the target's pacman database is skipped
(`/var/lib/pacman/local/<name>-<version>`), so after a restore udev is not
built again; chapter 8 installed it. `lfs-bootscripts` is the one that is
usually missing, so it is built. `mkpkg` checks the database itself as well;
the stage check only saves the round trip, and it prints what it skips.
`_seed_target` copies `steps/`, `pkgs/` and `files/` into `/sources/lfs-scripts`
first, because the archive from stage 4 leaves `sources/` out.

`_base` already ends with this, so it matters after a restore: the base is
there, but the bootscripts and the files may not be.

## config

`config.sh`: the files LFS chapter 9 asks you to write by hand.

* `/etc/hostname`, from `--hostname`, then the file already there, then this
  host's own name.
* `/etc/inittab` for the SysV init: runlevel 3 by default, the rc script per
  runlevel, ctrl-alt-del, sulogin, six `agetty` lines. Written only when
  `/etc/rc.d/init.d/rc` is in the target; without the bootscripts it would
  start nothing.
* `/etc/hosts` (localhost, the host name on 127.0.1.1, IPv6 loopback and
  multicast entries), `/etc/shells`, and `/etc/sysconfig/network` with
  `HOSTNAME=`, which the rc scripts read.
* `/etc/resolv.conf`, copied from the host when the target has none, so DNS
  works on the first boot.

Existing files are kept unless `--force` is given. `--dry-run` prints every
file it would write and needs no root.

## restore

`tar -xp` of a `lfs-rootfs.tar.xz` (stage 4) into `$LFS`, for reusing a base
instead of building it again. The archive holds paths relative to `/`.

A target that is not empty stops the stage, apart from `sources/`,
`lost+found/` and the mount points. Two flags say how to go on:

* `--clean` removes what an aborted build left: `tools/` (the temporary
toolchain), `usr/`, `etc/`, `var/`, `lib*/`, `bin/`, `sbin/`, `opt/`, `home/`,
`root/`, `mnt/`, `srv/`, `media/` and an empty `boot/`. Each removal is
printed, and the count at the end. `sources/`, `lost+found/`, the mount points
and a `boot/` that holds a `vmlinuz-*` stay. An entry it does not know stops
it, so nothing is guessed about. `install --archive` uses `--clean`.
* `--force` unpacks over the existing entries and removes nothing. `.tar.xz`, `.tar.gz`, `.tar.bz2`,
`.tar.zst` and `.tar` are handled. After a restore: `config`, `kernel` if the
archive has none, `boot`.

## boot

`boot.sh`: the fstab of the new system and the GRUB install, which is LFS
chapter 10.

1. Finds the device mounted at `$LFS` and its UUID, and the disk that holds it
   (`sda2` → `sda`, `nvme0n1p2` → `nvme0n1`). `--disk` overrides that.
2. Mode: EFI when `$LFS/boot/efi` is a mount point, BIOS otherwise. `--efi` and
   `--bios` force one.
3. Writes `/etc/fstab` from the UUIDs: root with the fstype it finds, the ESP
   as `vfat umask=0077 0 2` in EFI mode, and a `swap` line for every swap
   partition on the disk. An existing, non-empty fstab is kept; `--force-fstab`
   replaces it and copies the old one aside.
4. Writes `/etc/default/grub` when it is missing (`GRUB_DISTRIBUTOR="LFS"`,
   timeout 5, `quiet`, os-prober on).
5. Mounts the target's `/dev`, `/proc` and `/sys`, plus efivarfs at
   `$LFS/sys/firmware/efi/efivars` when the host booted with EFI, and runs
   `grub-install` in the chroot: `x86_64-efi` into `/boot/efi` with
   `--bootloader-id=LFS`, or `i386-pc` with the boot code on the disk.
6. If the EFI install cannot write NVRAM (common in a chroot), it retries with
   `--no-nvram --removable`, which puts `EFI/BOOT/BOOTX64.EFI` on the ESP.
7. Runs `grub-mkconfig -o /boot/grub/grub.cfg`.

`--dry-run` prints the fstab it would write and the two GRUB commands, and
needs no root. `--yes` skips the confirmation. It stops when `grub-install` is
not in the target, because GRUB is a chapter 8 package.

## iso

Calls `../blfs-scripts/iso/mkiso.sh --rootfs "$LFS" --output <file>`. It needs
`xorriso`, `mksquashfs`, `grub-mkimage` and `mtools` on the host, and root.

## Step order files

`steps/*.order` are plain lists, one name per line, consumed with a `while read`
loop. **Nothing in them is a comment**: a line that starts with `#` would be
treated as a package name. Add or reorder names there, not in the driver.

| File | Entries | Drives |
|---|---|---|
| `chapter05.order` | 5 | the cross toolchain: binutils-pass1, gcc-pass1, linux-headers, glibc, libstdc++ |
| `chapter06.order` | 17 | the temporary tools: m4, ncurses, bash, coreutils, diffutils, file, findutils, gawk, grep, gzip, make, patch, sed, tar, xz, binutils-pass2, gcc-pass2 |
| `chapter07.order` | 36 | the chroot and its tools, ending with pacman and pacman-contrib |
| `chapter08.order` | 121 | the base system, from rootfs and man-pages to pacman |
| `chapter09.order` | 2 | udev and lfs-bootscripts |

A name in `chapter05`, `chapter06` or `chapter07` maps to
`steps/<chapter>/<name>.sh` and runs the book's commands. A name in
`chapter08` or `chapter09` maps to `pkgs/<name>/PKGBUILD`.

The chapter 7 list is also the install order of the temporary tools, so
`glibc` appears twice in a full build: once in chapter 6 as a temporary copy in
`$LFS/tools`, once in chapter 7 inside the chroot.

## Autoresume

Each finished step writes `$LFS/sources/state/<stage>/<name>`: the `cksum` of
its step script (stages 1 and chapter 7) or of its `PKGBUILD` (stages 2, 3 and
9). Before a step runs the driver compares that value:

* equal: `skip <name> (done in an earlier run; AUTORESUME=0 builds it again)`.
* different or missing: the step runs again. An edited script is built again,
  so a marker never hides a change.
* a failure writes `failed, status N, <date>` in the same file, so the next
  run builds that step again.

`LFS_ONE=<name>` ignores the markers: it builds the one step you asked for.
`AUTORESUME=0` ignores all of them.

Stage 3 has its own markers (`state/3/`), so a re-run of a finished rebuild
skips those packages, and a stage-2 package does not hide a stage-3 rebuild.

## Keep going

`KEEP_GOING=1` makes stages 1, 2, 3, 7 and 9 go on to the next package after a
failure. Each failure prints its log tail, is recorded in the state file, and
is listed at the end of the stage:

```
these did not finish:
  gcc-pass2
run the stage again: finished steps are skipped
```

The stage exits non-zero even when it reached the end. Without `KEEP_GOING`
the first failure stops the stage, as before. The mount points are still
unmounted before that report.

## Re-running a stage

* `sources` skips a file that is already present and correct.
* Stage 1 removes `$LFS/sources/<dir>` and unpacks the archive again for every
  step, so a re-run never builds in a used tree. This matters: the
  linux-headers step's `find usr/include -type f ! -name '*.h' -delete` removes
  `usr/include/Makefile`, and `make mrproper` in that tree then stops at
  `usr/include/Makefile: No such file or directory`.
* `_unpack` skips an archive whose directory already exists in `$LFS/sources`
  (chapter 7 and the stages that use it).
* `mkpkg` installs through pacman, so an installed package is not rebuilt.
* Stages 1, 2, 3 and 7 skip a step that finished with the same file (see
  Autoresume). A half-built package is not cleaned up by the driver; remove
  `$LFS/sources/<dir>` and rerun, or delete its state file to force it.

## Related

* `README.md` — what the tree is, the kernel seed config, the menu, and what is
  not verified.
* `../docs/lfs-pacman/` — the chapter-by-chapter book this tree follows.
* `../blfs-scripts/README.md` — the next layer, which builds the desktop on top
  of this base.
