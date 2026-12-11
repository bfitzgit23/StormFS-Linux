# Chapter 16: Troubleshooting

Most failures in this build have five or six causes. This chapter lists them by
the stage where they appear, with the message you see and the command that
finds the cause.

## Keep a log

`bootstrap.sh` prints to the terminal and writes no log file. Keep the output:

```sh
sudo ./bootstrap.sh 2 2>&1 | tee build-base.log
```

When a build stops, the last twenty lines of `build-base.log` name the package
and the failing command. `mkpkg` runs `makepkg -L`, so each package also leaves
a build log in `/sources/<name>/` inside the target.

## The sources stage

### `download failed: <url>`

The host has no network, or the mirror is down, or the URL moved. Test it:

```sh
curl -fIL --max-time 20 "<url>" | head -n 1
```

A `404` means the file is not there; see chapter 15 for the three URLs this tree
already repoints.

### `md5 mismatch: <file>`

The download is incomplete or is a different file. Delete it and retry:

```sh
rm -f "$LFS/sources/<file>"
sudo ./bootstrap.sh sources
```

`bootstrap.sh sources` skips a file that already exists, so it never re-checks a
file it did not download. Deleting is the only way to force a new copy.

### `download failed: <url>` keeps coming back on Wi-Fi

A full source set is several GB, and a laptop Wi-Fi link that drops for a few
seconds used to end the run. `scripts/net.sh` now retries each file, resumes
where it stopped, and waits for the link before the next try:

* `wget` does the download, as the LFS book does it: `--continue` resumes a
  partial file, and 60 seconds without data counts as a dead link, so the next
  try starts instead of hanging,
* each attempt has a 600-second wall clock (`timeout`), because a mirror can
  accept the connection and then stall in the TLS handshake, where the read
  timeout never fires. `NET_ATTEMPT_LIMIT` changes it, and `--continue` keeps
  the bytes of the attempt that was stopped,
* after a failure it turns power saving off on every wireless interface, runs
  `rfkill unblock wifi`, and asks for the driver again when the interface is
  gone,
* ten tries per file, one minute of waiting between them.

A Dell DW1560 is a Broadcom BCM4352 (`14e4:43b1`). Only the proprietary `wl`
driver drives it: `brcmsmac`, `brcmfmac` and `b43` do not list that ID. `wl`
also stalls under load with power saving on. Print the state and fix it:

```sh
./bootstrap.sh net
```

The output names the card, the driver, the interface, the power setting and the
link. `power: on` means the fix did not run: `iw` is missing, or the command
did not run as root. By hand:

```sh
sudo iw dev wlan0 set power_save off
sudo rfkill unblock wifi
```

The setting lasts until the next boot. In the built system the `broadcom-wl`
package ships `wl`; add `/sbin/modprobe wl` to `/etc/rc.d/rc.modules`, and keep
the blacklist lines of `/etc/modprobe.d/broadcom-wl.conf`, because they stop
`bcma` from claiming the card first. That package now applies a 23-file patch
set that reaches Linux 7.2, but nobody has compiled it for 7.3.8, so the build
can still fail there. See chapter 16 of the BLFS book. Power saving off only
helps the host that runs the build.

## The toolchain stage

### `stage 1 must not run as root`

`makepkg` and `makepkg`'s build tools refuse root, and so does this stage:

```sh
# correct
./bootstrap.sh 1
```

The stage writes into `$LFS` as your own user. If `$LFS` belongs to root, give
your user write access to `tools/` and `sources/` instead of using sudo.

### `missing source: .../binutils-*.tar.*`

The tarball for that step is not in `$LFS/sources`. `_tarball` finds a source by
name pattern, so a different version than the book's leaves nothing to find.
Run the sources stage again and compare the file name with the step:

```sh
ls "$LFS/sources" | grep binutils
grep binutils lfs-scripts/steps/chapter05.order
```

## The base stage

### `chroot: failed to run command '/usr/bin/env': No such file or directory`

The chroot has no `/usr/bin/env`. Either chapter 7 did not finish, or the
filesystems are not mounted. Check both:

```sh
ls "$LFS/usr/bin/env"
mountpoint "$LFS/dev" "$LFS/proc" "$LFS/sys"
```

`_mountfs` runs at the start of stage 2 and mounts all four. After a reboot or a
killed run they can be gone; run the stage again, or mount them by hand:

```sh
sudo mount --bind /dev  "$LFS/dev"
sudo mount -t proc  proc  "$LFS/proc"
sudo mount -t sysfs sysfs "$LFS/sys"
sudo mount -t tmpfs tmpfs "$LFS/run"
```

### `mkpkg: makepkg produced no package for <name>`

`makepkg` exited without a package. Read its log:

```sh
sudo chroot "$LFS" /bin/bash
less /sources/<name>/*.log
```

The last hundred lines name the command that failed. The four usual causes:

| Cause | Sign |
|---|---|
| a missing `=` or `{` in the PKGBUILD | a bash syntax error in the first lines |
| an `.install` file the tree does not ship | `install file ... not found` |
| a configure option the new version dropped | `configure: error: unrecognized option` |
| a missing build dependency | `command not found` during `make` |

Check the directory first:

```sh
ls lfs-scripts/pkgs/<name>
```

A PKGBUILD that names `install=` needs that file next to it.

### `failed to commit transaction (conflicting files)`

Two packages ship the same path and the second one wins only with `--overwrite`.
`mkpkg` passes it, so this error appears only when you run `pacman -S` by hand:

```sh
pacman -S <name> --overwrite '*'
```

If the file genuinely belongs to the other package, fix the recipe instead.

### `error: target not found: <name>`

The package is not in the `[lfs]` database. Either `repo-add` did not run, or
pacman has not refreshed:

```sh
pacman -Syu
pacman -Ss <name>
ls /srv/pacman/repos/lfs
```

### `error: failed to prepare transaction (could not satisfy dependencies)`

`mkpkg` passes `-dd`, so this is a hand-run command. Add the missing package,
or use `-dd` for a first install:

```sh
pacman -S <name> -dd
```

`-dd` is not a fix; it is a way past a dependency that the order file already
guarantees. A dependency on a package that is not installed at all is a bug in
the recipe.

## The 32-bit build

### `/usr/bin/ld: cannot find Scrt1.o`

`gcc -m32` has no 32-bit startup files. The base was built without multilib:

```sh
gcc -m32 -print-libgcc-file-name
```

A path without `/32/` confirms it. Rebuild the base stage with
`LFS_MULTILIB=1`; see chapter 13.

### A 32-bit program cannot find its library

The library is on disk but not in the loader cache:

```sh
ls /usr/lib32/libX11.so*
ldconfig -p | grep '/usr/lib32'
cat /etc/ld.so.conf.d/lib32.conf
```

`lib32-glibc` writes that file. If it is missing, run the multilib group again
and then `ldconfig`.

## The kernel and boot

### `Kernel panic - not syncing: VFS: Unable to mount root fs`

The kernel mounted no root filesystem. Check the `root=` value in
`/boot/grub/grub.cfg`, check `/etc/fstab`, and check that the kernel has the
driver for the filesystem: a root on Btrfs or XFS needs that driver built in or
an initramfs that loads it.

### `Kernel panic - not syncing: No working init found`

`/sbin/init` is missing or is not executable:

```sh
ls -l "$LFS/sbin/init"
pacman --root "$LFS" -Q sysvinit
```

The sysvinit package provides it. A `CHROOT` error before this point usually
means chapter 9 never finished.

### A service fails at boot

Read the script and run it by hand:

```sh
sh -x /etc/rc.d/init.d/<service>
```

`rc.site` decides whether boot messages print one per line. Turn `IPROMPT` on
in `/etc/sysconfig/rc.site` to see them; the default hides them behind a
progress line.

### The system boots but there is no network

```sh
ip addr show
cat /etc/sysconfig/ifconfig.*
service network status
```

The bootscripts bring up an interface only when its file says `ONBOOT="yes"`.
A file named `ifconfig.eth0` does nothing when the kernel named the device
`enp0s3`; rename the file to match `ip addr`.

## Disk and time

A full base build wants 30 GB free: 10 GB for the toolchain and temporary
tools, and 15 to 20 GB for chapter 8 and its source trees. `df -h "$LFS"`
before you start saves a failure at package 100 of 120.

`rootfs` makes the empty tree, `man-pages` and `iana-etc` are small, and `gcc`,
`glibc` and `python` are the three long ones. A build that spends an hour on
`gcc` is normal.

> **Status:** the messages above come from the tools this tree ships (`mkpkg`,
> `bootstrap.sh`, pacman) and from the LFS book. None of them was reproduced on
> a real failed build here, because no build was run.
