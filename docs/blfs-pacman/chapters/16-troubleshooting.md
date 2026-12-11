# Chapter 16: Troubleshooting

This chapter goes in the order things go wrong: one package, one group, the
package manager itself, the desktop, the 32-bit runtime, the boot, the ISO.

## One package fails

A group stops at the first failure, and the driver prints the last 30 lines of
that package's log. The full log is in `logs/pkg/<name>.log`:

```sh
$ tail -n 60 blfs-scripts/logs/pkg/xfce4-panel.log
$ grep -n "error:\|No package\|not found" blfs-scripts/logs/pkg/xfce4-panel.log
```

The log starts with `# build <name> at <date>` and then the `mkpkg` output:
the makepkg header, the configure or meson call, the compile lines and the
install step. The first error is the one to read; later lines are usually the
fallout.

Two failures look alike and are not:

* `error: target not found: <name>` from pacman means the package was built, but
  under a different name or not added to the repository. Look at
  `/srv/pacman/repos/lfs` and `pacman -Ss <name>`.
* `Package requirements ... were not met` from pkg-config means a build
  dependency is missing from the target. The lines after it name the `.pc`
  files it wanted.

## One group stops early

A package that never ran has no line in `state/build.state`. That is not a
package failure: the group stopped before it.

```sh
$ ./blfs.sh status | tail -20
```

Fix the failing package, then run the same command again. Finished packages are
skipped:

```sh
$ ./blfs.sh desktop
 skip pkg:xfce4-session (done, FORCE=1 to redo)
```

`FORCE=1` rebuilds everything in the group, which is only worth it when you
changed the recipe or the manifest row.

## "no PKGBUILD for <name>"

`build_pkg` copies `pkgs/<name>/` or `work/ports/<name>/` into the target. An
error here means the port was never generated:

```sh
$ ./blfs.sh ports
generated 63 PKGBUILD(s) from x11.conf
...
```

A hand-written package in `manifest/blfs.conf` whose directory is missing is a
typo in the group file, not a missing port. Check the name against `ls
blfs-scripts/pkgs`.

## "mkpkg missing in the target"

`mkpkg` is installed into the base system by `lfs-scripts` stage 2. The driver
tries to install it from `../lfs-scripts/files/mkpkg` when it is absent; if
that file is missing too, the base was not built by this tree:

```sh
# ls -l /mnt/lfs/usr/bin/mkpkg
```

## The package manager itself

`[lfs]` is a local repository with `SigLevel = Optional TrustAll`:

```text
[lfs]
SigLevel = Optional TrustAll
Server = file:///srv/pacman/repos/lfs
```

So a signature error here is not a key problem - nothing is signed - it is a
database or file problem:

| Message | Cause |
|---|---|
| `database file for 'lfs' does not exist` | `repo-add` never ran, or the db was deleted. `mkpkg` creates it on the next build. |
| `database is locked` | another pacman or makepkg is running. Wait, or `rm -f /var/lib/pacman/db.lck` after you are sure. |
| `failed to commit transaction (conflicting files)` | a file is owned by two packages, usually a package built twice with a different name. `pacman -Qo <file>` says who owns it. |
| `failed retrieving file 'x.pkg.tar.zst' from lfs` | the package file is gone from `/srv/pacman/repos/lfs` but the db still lists it. `repo-add` again, or delete the db entry. |

`mkpkg` runs `pacman -Syu --noconfirm` and then `pacman -S <name>
--overwrite '*' -dd`. The `-dd` skips the dependency check on purpose: the
package was just built, and its dependencies are in the same repository or
already installed. That is also why a missing dependency shows up at run time
rather than at install time.

## The desktop does not start

`blfs.sh check` runs `pkg-config --exists` for the modules the desktop needs:

```sh
$ ./blfs.sh check
warn missing pkg-config modules: gtk+-3.0 libnotify
```

Build the x11 group first, then the desktop. If the modules are there and XFCE
still fails, look at the session:

```sh
$ startxfce4
(missing dbus)
$ dbus-launch startxfce4
```

A session that starts but shows no panel is usually `xfce4-panel` crashing on a
missing plugin library. `~/.xsession-errors` and the terminal output have the
name.

For LightDM, the log is the only place that knows what happened:

```sh
# tail -n 40 /var/log/lightdm/lightdm.log
# grep -i greeter /var/log/lightdm/lightdm.log
```

A black screen with a running daemon is a greeter problem: check that
`/usr/share/xgreeters/lightdm-gtk-greeter.desktop` exists and that
`greeter-session` names it without the suffix.

## The 32-bit build fails at once

```text
checking for 32-bit support... no
error: gcc does not support -m32
```

The base gcc was built without multilib. Check it in the target:

```sh
# gcc -m32 -print-libgcc-file-name
/usr/lib/gcc/x86_64-pc-linux-gnu/16.2.0/32/libgcc.a
```

A path with `/32/` means it works. An error means you must rebuild the base
with multilib support before you continue:

```sh
$ LFS_MULTILIB=1 sudo -E ./lfs-scripts/bootstrap.sh 2
```

The `multilib` group also needs `MULTILIB=1` in the environment; `blfs.sh`
skips the group otherwise:

```sh
# MULTILIB=1 ./blfs.sh multilib
```

## The ISO build fails

The steps are recorded, so the first useful command is the state:

```sh
$ cat blfs-scripts/work/iso/.state
check=ok
prepare=ok
overlay=ok
squashfs=fail
```

Then the step log:

```sh
$ tail -n 40 blfs-scripts/work/iso/logs/squashfs.log
```

| Symptom | What it means |
|---|---|
| `check` fails with "missing host tools" | install what the message prints, then run again |
| `check` fails with "no kernel module tree" | the kernel was never built in the target; `blfs.sh base kernel` |
| `check` fails with "filesystems are mounted below" | unmount them; the builder will not copy a tree with a mount in it |
| `squashfs` fails with "is not readable" | `mksquashfs` wrote a file that does not start with `hsqs`; usually out of disk |
| `initramfs` fails inside dracut | the kernel version and `/lib/modules` disagree; check `ls /boot` and `ls /lib/modules` |
| `efi` fails with "grub x86_64-efi modules not found" | the host has no `grub-mkimage` and the target has no `/usr/lib/grub/x86_64-efi`; install GRUB in the target |
| `syslinux` fails on a missing `.c32` | the syslinux 6.03 archive was not unpacked; delete `work/iso/tmp` and run again |
| `iso` fails in xorriso | read its first error: a missing file under `work/iso/live` is the usual one |

Start over only when the work tree is the problem:

```sh
$ ./blfs-scripts/iso/mkiso.sh --rootfs /mnt/lfs --output iso/stormfs.iso --no-resume
```

## The image boots but does not find the root filesystem

The live medium is found by volume label. If the link in `/run/stormfs` is
missing:

```sh
# blkid
# ls /boot/rootfs.sfs /LiveOS/squashfs.img
# cat /etc/rc.d/rc.local | head -20
```

A different `-volid` in the `xorriso` call, or a `bootargs` file from an older
run, gives a kernel that looks for `CDLABEL=STORMFS` on a medium that does not
have it.

## An installer module fails

Run Calamares from a terminal with debug output:

```sh
# calamares -d 2>&1 | tee /var/log/calamares.log
```

The failing module prints its name and the file it read. The three
shellprocess instances write their own output into the Calamares log, so
`shellprocess@sysv-services` failing means `scripts/sysv-enable.sh` failed -
read its output there.

## The Wi-Fi link drops during a long group

`fetch()` in `lib/common.sh` uses `../scripts/net.sh`: `wget` does the download,
as in the LFS book, with `--continue` and ten tries per file. One minute passes
between tries, and 60 seconds without data counts as a dropped link. Before the
first download it turns Wi-Fi power saving off.

A Dell DW1560 is a BCM4352 (`14e4:43b1`). Only the proprietary `wl` driver
drives it; `brcmfmac` has no support for that ID, so a target without
`broadcom-wl` has no wireless interface at all. Check the host:

```sh
$ ./blfs-scripts/blfs.sh net
network
  card:    Broadcom BCM4352 (Dell DW1560, 14e4:43b1)
  driver:  wl
  iface:   wlan0 (up)
  power:   off
  link:    ok
```

`power: on` in that output means `iw` is missing or the script is not root:

```sh
$ sudo iw dev wlan0 set power_save off
```

The setting is lost at the next boot. In the target, `wl` is in the
`broadcom-wl` package and loads from `/etc/rc.d/rc.modules`.

The 2015 vendor source does not compile as it ships, so the package carries a
26-file patch set in `pkgs/broadcom-wl/patches/`. It adds the timer,
`proc_ops`, `set_fs`, cfg80211, gcc, objtool and `strscpy` fixes that the
kernel needs from 4.7 up to 7.3, plus three files from the Gentoo
`broadcom-sta` ebuild that prepare for the Linux-next key API (024), replace
the gcc version test (025) and drop a dead shim (026).

That set is **partly verified**. The 26 files apply in order and compile into
`wl.ko` against Linux 7.3.4 on a Dell with a BCM4352, through the Gentoo
ebuild of the same source. They were not built in this tree and not against
7.3.8, so the first real `./blfs.sh drivers` may still stop with an error that
names a 7.3 function. That means one more patch file is
needed; the log line and the kernel tree tell you which. Until then, treat a
built system as having no `wl` driver, and keep the host download retries in
mind: they keep the sources coming, not the Wi-Fi up.

## Where the truth is

| Question | Command |
|---|---|
| What is finished? | `./blfs.sh status` |
| Why did this package fail? | `logs/pkg/<name>.log` |
| What order will it use? | `./blfs.sh deps <group>` |
| Is a group buildable yet? | `./blfs.sh deps` (cross-group check) |
| What does the installed system have? | `pacman -Q`, `pacman -Qi <name>` |
| Who owns this file? | `pacman -Qo <path>` |
| Is the ISO step finished? | `cat work/iso/.state` |
