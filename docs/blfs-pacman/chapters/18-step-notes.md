# Chapter 18: Step Notes

The chapters describe the order. This appendix describes each script that does
the work: what it reads, what it writes and how to tell that it worked.

Read a note like this:

| Field | Meaning |
|---|---|
| Script | the function or file that runs |
| Does | the action, in one or two sentences |
| Writes | files, logs or state that change |
| Check | a command that confirms the result |
| Failure signs | what you see when it did not work |

Two rules for the whole appendix:

* Nothing here was run. Every command is a plan until you run it on a real
  target, and every path is the one the code uses, not a path that was seen.
* The notes describe the code in `blfs-scripts/`. If a function changes, the
  note is wrong; the code is always right.

## Where the results land

| Path | Written by | Holds |
|---|---|---|
| `state/build.state` | `run_step` and `step_begin` | one `step=state` line per package and stage |
| `logs/pkg/<name>.log` | `build_pkg` | the full `mkpkg` output of one package |
| `work/ports/<name>/PKGBUILD` | `gen_pkgbuild` | a generated recipe, one per manifest row |
| `work/dep.map`, `work/dep.bad` | `resolve_groups` | the group map and the cross-group errors; deleted after the run |
| `$LFS/srv/pacman/repos/lfs` | `mkpkg` (inside the target) | the `[lfs]` repository and its database |
| `$LFS/sources/blfs-ports/<name>` | `build_pkg` | the recipe copied into the target |
| `work/iso/.state`, `work/iso/logs/<step>.log` | `iso/mkiso.sh` | ISO step state and logs |
| `$LFS/etc/calamares` | `calamares/install-preset.sh` | settings, branding, modules, scripts |
| `$LFS/boot/initramfs-<kver>.img` | `/usr/lib/stormfs/initramfs.sh` | the initramfs dracut writes |

`state/build.state` is the only memory between runs. A line is `ok`, `fail` or
`running`. `ok` steps are skipped, `fail` and `running` steps run again, and
`FORCE=1` makes every step run again.

## The driver commands

### `./blfs.sh status`

- Script: `state_summary` in `lib/common.sh`.
- Does: reads `state/build.state` and prints one row per recorded step.
- Writes: nothing, except creating an empty state file when none exists.
- Check: every step you expect is there. `pkg:<name>` is one package,
  `initramfs` is the dracut step, `installer:preset` is the Calamares copy.
- Failure signs: a step that stays `running` means the build stopped or the
  machine died inside that step; a step that says `fail` has a log.

### `./blfs.sh host [--install]`

- Script: `deps_report` and `deps_check` from `lib/deps.sh`, which now reads
  the shared mapping in `../scripts/host-deps.sh`.
- Does: finds the host package manager, lists the missing build tools, and
  prints the exact install command. With `--install` it runs that command, as
  root or through `sudo`.
- Writes: host packages, and nothing inside the target.
- Check: `./blfs.sh host` prints `ok host tools present`.
- Failure signs: `still missing: ...` after the install means a package name
  differs on this distribution. Gentoo has no `dpkg-dev` package at all; the
  Debian tools needed for the apt tree are `app-arch/dpkg` and
  `sys-apps/fakeroot` there.

### `./blfs.sh layout`

- Script: `cmd_layout` in `blfs.sh`, then `create_layout` in `lib/common.sh`,
  which runs `../lfs-scripts/layout.sh --target $LFS`.
- Does: makes the FHS tree of LFS chapter 7 in the target: `/usr`, `/etc`,
  `/var`, `/boot`, `/home`, `/opt`, `/srv`, `/media`, `/proc`, `/sys`, `/dev`,
  `/run`, `/usr/local`, the man trees, `/var/run -> /run` and
  `/var/lock -> /run/lock`. `/root` is 0750, `/tmp` and `/var/tmp` are 1777.
- Writes: directories, two symlinks and the modes under `$LFS`. The script
  creates `$LFS` itself when the mount point is empty, and a second run only
  fills the gaps.
- Check: `sudo ./blfs.sh layout` ends with `ok layout ready: /mnt/lfs`; add
  `--check` to `lfs-scripts/layout.sh` to list what is missing.
- Failure signs: `must run as root (use sudo)` means it ran without `sudo`;
  `refusing to use ...` means `LFS` names a system path. Every later build
  command calls this step itself when the tree is missing, so an empty
  partition no longer fails with a bare chroot error.

### `./blfs.sh check`

- Script: `cmd_check` in `blfs.sh`.
- Does: mounts the target and runs `pkg-config --exists` inside the chroot for
  `glib-2.0`, `gtk+-3.0`, `x11`, `xrandr`, `dbus-1` and `libnotify`.
- Writes: nothing.
- Check: `ok desktop prerequisites present`.
- Failure signs: `missing pkg-config modules: ...` names what the next group
  needs. The usual cause is that `x11` did not finish.

### `./blfs.sh base [stage]`

- Script: `cmd_base` in `blfs.sh`, which runs `../lfs-scripts/bootstrap.sh`
  with `LFS` and `KERNEL` in the environment.
- Does: passes one stage of the base build through: `sources`, `1`, `2`, `3`,
  `kernel`. The default stage is `2`. The stage itself is documented in the
  LFS (with pacman) book.
- Writes: whatever that stage writes under `$LFS`; no `build.state` line,
  because the base driver has its own progress.
- Check: `$LFS/usr/bin/sh` exists after stage 2, `$LFS/boot/vmlinuz-<kver>`
  after `base kernel`.
- Failure signs: the base driver stops at the first failing step and prints the
  step name; re-run the same stage.

### `./blfs.sh ports`

- Script: `cmd_ports`, then `gen_manifest` and `resolve_groups` from
  `lib/ports.sh`.
- Does: writes one PKGBUILD per manifest row into `work/ports/<name>/`, then
  checks that no row needs a package that a later group builds.
- Writes: `work/ports/*/PKGBUILD`, and the warning list on the terminal.
- Check: `generated N port(s) from <file>` for each table, then
  `ok every dependency is built in this group or an earlier one`.
- Failure signs: `fix the order above before building` means a group in
  `manifest/blfs.conf` is in the wrong place; the build would fail at install
  time.

### `./blfs.sh deps [group]`

- Script: `cmd_deps` and `group_members` in `lib/ports.sh`.
- Does: with a group, prints that group's packages in dependency order. Without
  a group, runs the same cross-group check as `ports`.
- Writes: nothing.
- Check: the names you expect, in the order you expect. `deps x11` starts with
  the protocol headers and ends with `gtk3`, `libnotify` and the `xcb-util`
  helpers.
- Failure signs: a warning names the package and the group that builds it too
  late.

### `./blfs.sh kernel`

- Script: `build_group kernel`.
- Does: builds `linux-firmware` and `dracut` as packages.
- Writes: two `pkg:<name>` lines, two logs, and the repository entries. The
  firmware goes to `/usr/lib/firmware`, about 1.5 GiB installed.
- Check: `chroot /mnt/lfs pacman -Q linux-firmware dracut`, and
  `chroot /mnt/lfs test -x /usr/lib/stormfs/initramfs.sh`.
- Failure signs: a full disk while unpacking the firmware, or `makepkg` failing
  on dracut's `configure`.

### `./blfs.sh initramfs`

- Script: `cmd_initramfs`.
- Does: runs `/usr/lib/stormfs/initramfs.sh` inside the target, which calls
  dracut for every installed kernel and writes one image per kernel.
- Writes: `$LFS/boot/initramfs-<kver>.img` and the step `initramfs`.
- Check: `ls -l /mnt/lfs/boot/initramfs-*.img`.
- Failure signs: `no initramfs generator` means the `kernel` group did not
  install dracut; a dracut error is the reason the image is missing.

### `./blfs.sh drivers`

- Script: `build_group drivers`.
- Does: builds `nvidia` and `broadcom-wl`. The kernel module is compiled in the
  target against the running kernel's headers.
- Writes: `pkg:nvidia`, `pkg:broadcom-wl`, logs, and modules under
  `/usr/lib/modules/<kver>/`.
- Check: `chroot /mnt/lfs modinfo nvidia` (after `depmod`, which the package's
  `post_install` runs).
- Failure signs: a missing `/lib/modules/<kver>/build` says the kernel headers
  are not installed. `broadcom-wl` applies its 26-file patch set from
  `patches/` before it builds. That set compiles against 7.3.4 elsewhere, but
  this tree is unproven: a 7.3.8 error names the function that needs the next
  patch.

### `./blfs.sh x11`

- Script: `build_group x11`.
- Does: builds the rows of `manifest/x11.conf` in dependency order, then `dbus`,
  `ttf-liberation` and `ttf-dejavu`.
- Writes: one `pkg:<name>` line per package, one log each, the repository
  entries.
- Check: `./blfs.sh check` reports no missing module for `x11`,
  `gtk+-3.0` and `dbus-1`.
- Failure signs: the group stops at the first failing package; the last 30
  lines of the log are printed on the terminal.

### `./blfs.sh multilib`

- Script: `build_group multilib` with `MULTILIB=1`.
- Does: builds `lib32-glibc`, the 22 rows of `manifest/lib32.conf`, then
  `lib32-nvidia-utils`.
- Writes: `pkg:lib32-*` lines, logs, files under `/usr/lib32`.
- Check: `chroot /mnt/lfs ls /usr/lib32/ld-linux.so.2` and
  `chroot /mnt/lfs /usr/bin/ldconfig -p | grep lib32` (or `ldconfig -p` and
  look for the `/usr/lib32` entries).
- Failure signs: `gcc -m32` failing in the first package means the base gcc
  was built without `LFS_MULTILIB=1`; the group then skips when `MULTILIB=0`.

### `./blfs.sh desktop`

- Script: `build_group desktop` (the menu also runs `cmd_check` first).
- Does: builds the 68 rows of `manifest/xfce.conf`, then `lightdm` and
  `lightdm-gtk-greeter`.
- Writes: `pkg:*` lines and logs; `/etc/lightdm`, `/etc/rc.d/init.d/lightdm`
  and the greeter entries come from the packages.
- Check: `chroot /mnt/lfs test -x /usr/bin/xfce4-session` and
  `chroot /mnt/lfs test -f /usr/share/xgreeters/lightdm-gtk-greeter.desktop`.
- Failure signs: XFCE packages failing at configure usually mean `gtk3`,
  `libxfce4util` or `xfce4-panel` earlier in the group did not install.

### `./blfs.sh extras`

- Script: `build_group extras`.
- Does: builds the eleven hand-written packages: browsers, office, Wine,
  VirtualBox, gparted, mintstick, Discord, RustDesk and oh-my-bash.
- Writes: `pkg:*` lines, logs, and large repository entries.
- Check: `chroot /mnt/lfs pacman -Q firefox-bin chromium-bin libreoffice-bin`.
- Failure signs: a vendor `.deb` or `.run` that changed its layout, or a full
  disk. These recipes install even when a run-time library is missing; the
  program then fails at launch.

### `./blfs.sh qt6`

- Script: `build_group qt6`.
- Does: builds `qtbase` 6.12.1, the only row of that group.
- Writes: `pkg:qtbase`, a log, and Qt6 libraries under `/usr/lib`.
- Check: `chroot /mnt/lfs pkg-config --modversion Qt6Core`.
- Failure signs: configure errors about OpenSSL, dbus or sqlite mean the base
  or the `x11` group is incomplete.

### `./blfs.sh slfs`

- Script: `build_group slfs`.
- Does: builds `go-bin`, `jdk-bin`, `rust-bin`, then the 140 rows of
  `manifest/slfs.conf`.
- Writes: `pkg:*` lines, logs, and the repository entries. Rust packages fetch
  crates during the build, so this group needs the network inside the target.
- Check: `chroot /mnt/lfs cargo --version`, `go version`, `java -version`.
- Failure signs: the first Cargo package fails when `rust-bin` is missing or
  the target has no DNS.

### `./blfs.sh installer`

- Script: `cmd_installer`.
- Does: builds the `installer` group (`calamares`), then runs
  `calamares/install-preset.sh "$LFS"` on the host and records the step
  `installer:preset`.
- Writes: `pkg:calamares`, `installer:preset`, and `/etc/calamares` in the
  target.
- Check: `ls /mnt/lfs/etc/calamares` shows `settings.conf`, `branding/`,
  `modules/` and `scripts/`; the script also warns when the brand name is not
  `storm`.
- Failure signs: the preset step exits 1 when `$LFS/etc` does not exist, when a
  needed file is missing, or when a module config calls `systemctl`.

### `./blfs.sh iso [file.iso]`

- Script: `cmd_iso`, which runs `iso/mkiso.sh --rootfs "$LFS" --output ...`.
- Does: copies the target, compresses it, builds the live initramfs, the EFI
  image and the syslinux tree, then writes one hybrid image.
- Writes: the ISO file (default `iso/stormfs-YYYYMMDD.iso`), plus
  `work/iso/.state` and `work/iso/logs/`.
- Check: `xorriso -indev <file> -toc 2>/dev/null | head`, and boot it.
- Failure signs: a missing host tool is named before any work starts; steps
  resume, so re-run the same command after a fix.

### `./blfs.sh all [file.iso]`

- Script: `cmd_all`.
- Does: `host --install`, `ports`, the base if `$LFS/usr/bin` is missing, every
  group in order, `initramfs`, then the ISO.
- Writes: everything above; the base stages only when the target is absent.
- Check: the last line names the ISO. Read the first log of each group on a
  first run.
- Failure signs: a failed group stops `all` with `re-run './blfs.sh <group>'`,
  which is the resume path.

### `./blfs.sh clean`

- Script: the `clean` branch in `blfs.sh`.
- Does: asks first, then removes `work/`, `state/` and `logs/`.
- Writes: deletes those three directories.
- Check: `state/build.state` is gone.
- Failure signs: none. The target and the repository in it are not touched, so
  a re-run rebuilds only what the state file forgot.

### `./blfs.sh` with no command

- Script: `menu` in `blfs.sh`, using `lib/tui.sh`.
- Does: shows the same commands as a menu with `dialog`, else `whiptail`, else
  a numbered text menu.
- Writes: the same as the command it calls.
- Check: the title shows the target path, so you can see which `$LFS` will be
  changed.
- Failure signs: a menu that will not draw over ssh; set `TUI=plain`.

## The helper libraries

### `lib/common.sh`

Loaded by `blfs.sh` first. It fixes the build root, the paths and the state
file, and every other file uses those names.

| Function | Does | Writes |
|---|---|---|
| `msg`, `ok`, `skip`, `warn`, `err`, `die` | one line of coloured output; `die` exits 1 | terminal only |
| `have`, `is_root`, `need_root`, `need_user` | tool and user checks | nothing |
| `need_target` | stops unless `$LFS/usr` exists and the caller is root | nothing |
| `_state_init` | creates `state/`, `logs/`, `cache/` and an empty state file | directories |
| `step_state`, `step_begin`, `step_done`, `step_fail`, `step_is_done` | one record in `build.state`, rewritten in place | `state/build.state` |
| `run_step <id> <command>` | skips an `ok` step unless `FORCE=1`, records the result | `build.state` |
| `_mounts`, `_umounts` | bind `/dev`, mount `/proc`, `/sys`, tmpfs on `/run` | mount table |
| `in_target <command>` | runs a command in the chroot with a clean environment | whatever the command writes |
| `log_run <file> <command>` | writes a header and the output to one log | the log file |
| `fetch <url> <dest>` | downloads once, keeps a `.part` file on failure | the download |
| `state_summary` | prints the state file | nothing |

The path block is the part to know: `BLFS_ROOT` comes from `BLFS_SCRIPTS_DIR`,
then `BASH_SOURCE`, then the parent of `lib/`. If it cannot find
`manifest/blfs.conf` it stops with a message. That lookup exists because a
sourced file keeps the caller's `$0`.

### `lib/tui.sh`

| Function | Does |
|---|---|
| `tui_tool` | prints `dialog`, `whiptail` or `plain`; `TUI=` forces one |
| `tui_menu` | prints the chosen tag, or fails when the answer is empty |
| `tui_input` | prints the answer, prompt goes to stderr so `$(...)` stays clean |
| `tui_yesno` | returns 0 for yes |
| `tui_checklist` | prints the enabled tags, one per line |

Every function works with no TUI program. That is why the driver runs over
ssh and in scripts.

### `lib/deps.sh`

Host tools only. The tool-to-package mapping now lives in
`../scripts/host-deps.sh` and is shared with `lfs-scripts` and `apt-scripts`.

| Function | Does |
|---|---|
| `host_manager` | finds `apt-get`, `dnf`, `pacman`, `zypper`, `apk`, `xbps-install`, `emerge`, and others |
| `missing_tools [list]` | tools from the list that are not on `PATH` |
| `map_tool <tool> <manager>` | the package name for that manager |
| `install_cmd <manager> <pkgs>` | the exact command |
| `deps_check [--install] [--iso]` | the whole check, optionally run |
| `deps_report` | host facts for `status` and `host` |

The Gentoo case is the one to remember: there is no `dpkg-dev` package, `dpkg`
is `app-arch/dpkg`, and `fakeroot` is `sys-apps/fakeroot`. Those names are in
the shared file, so the pacman tree and the apt tree agree.

### `lib/ports.sh`

Turns a manifest into PKGBUILDs and answers the build order.

| Function | Does | Writes |
|---|---|---|
| `_manifest_lines <file>` | drops comments and blank lines | nothing |
| `gen_pkgbuild <manifest> <name> <out>` | reads one row and writes the whole recipe: metadata, `depends`, `source`, patches, `prepare()`, `build()`, `package()` | `work/ports/<name>/PKGBUILD` |
| `gen_manifest <manifest>` | runs `gen_pkgbuild` for every row and prints the count | the same, one per row |
| `port_names <manifest>` | the names in file order | nothing |
| `_topo_names <manifest>` | names sorted by the `depends` column; a cycle keeps file order and warns | nothing |
| `group_order` | the group column of `manifest/blfs.conf`, first use wins | nothing |
| `_dep_map`, `resolve_groups` | maps package to group and warns when a row needs a later group | nothing (`work/dep.*`, removed after) |
| `group_members <group>` | `name dir` pairs in build order | nothing |
| `manifest_for <name>` | the table that holds a row | nothing |
| `port_version <manifest> <name>` | the version field | nothing |

Two properties matter when you edit a manifest:

* **The rewrite is idempotent.** `gen_pkgbuild` writes a temporary file and
  replaces the old `PKGBUILD` only when the content differs (`cmp -s`), so a
  re-run keeps file times and makepkg's checksum cache.
* **There is no tail check here.** The apt tree rewrites a file whose last line
  is short, because that host truncated files. `lib/ports.sh` has no such
  guard, so if a generated `PKGBUILD` looks cut, run `./blfs.sh ports` again.

## The hand-written recipes

Twenty-seven recipes are written by hand, because a manifest row cannot express
them: a prebuilt bundle, a second configure pass, an install script, or a
choice of features. The versions below are the `pkgver` lines in the files.

| Recipe | Version | Why hand-written | What it installs | Check |
|---|---|---|---|---|
| `broadcom-wl` | 6.30.223.271 | kernel module from old vendor source | `wl.ko`, blacklist, `modules-load.d` | `modinfo wl` |
| `calamares` | 3.3.14 | cmake options, Qt6 or Qt5 chosen at build time | `/usr/bin/calamares`, modules, no config | `calamares -v` |
| `chromium-bin` | r1767915 | prebuilt snapshot, no toolchain | `/opt/chromium`, two launchers, SUID sandbox | `chromium --version` |
| `dbus` | 1.16.6 | needs a `messagebus` user, machine-id, boot script | daemon, `/etc/dbus-1`, `/etc/rc.d/init.d/dbus` | `service dbus status` |
| `discord` | 1.0.173 | vendor `.deb`, a bootstrapper | `/usr/share/discord`, symlinks, entry | `discord --version` |
| `dracut` | 113 | needs its own config and helper script | dracut, `/etc/dracut.conf.d/stormfs.conf`, `/usr/lib/stormfs/initramfs.sh` | `dracut --version` |
| `firefox-bin` | 162.0 | Mozilla tarball, needs its own directory | `/opt/firefox`, `/usr/bin/firefox` | `firefox --version` |
| `go-bin` | 1.27.5 | Go needs a Go bootstrap compiler | `/usr/lib/go`, `/usr/bin/go`, `/etc/profile.d/go.sh` | `go version` |
| `gparted` | 1.8.0 | configure options and a polkit policy | `/usr/sbin/gparted`, policy, entry | `gparted --version` |
| `jdk-bin` | 17.0.21.1 | a JVM needs an earlier JDK | `/opt/openjdk-17-bin`, `/opt/jdk`, `/etc/profile.d/jdk.sh` | `java -version` |
| `lib32-glibc` | 2.44 | second glibc pass, custom loader path | `/usr/lib32`, `/etc/ld.so.conf.d/lib32.conf` | `ls /usr/lib32/ld-linux.so.2` |
| `lib32-nvidia-utils` | 620.85.02 | 32-bit libraries from the same `.run` | 32-bit GL/EGL/CUDA in `/usr/lib32` | `ldconfig -p | grep libGL` |
| `libreoffice-bin` | 26.8.3 | bundle of `.deb` files | `/usr/lib/libreoffice`, `/usr/bin/soffice` | `soffice --version` |
| `lightdm` | 1.32.0 | needs `lightdm` user, configs, SysVinit script | daemon, `/etc/lightdm`, init script | `lightdm --version` |
| `lightdm-gtk-greeter` | 2.0.9 | the greeter LightDM lacks | `/usr/share/xgreeters/*.desktop`, `/etc/lightdm/lightdm-gtk-greeter.conf` | `test -f /usr/share/xgreeters/lightdm-gtk-greeter.desktop` |
| `linux-firmware` | 20261124 | a blob tree, nothing to compile | `/usr/lib/firmware`, licences | `ls /usr/lib/firmware | head` |
| `mintstick` | master.mint27 | Python and GTK, no build | `/usr/lib/mintstick`, `/usr/bin/mintstick` | `mintstick --help` |
| `nvidia` | 620.85.02 | vendor `.run`, module built on the target | modules, GL/EGL/CUDA, tools, `modprobe.d` | `modinfo nvidia` |
| `oh-my-bash` | 94c2977 | no releases, one pinned commit | `/usr/share/oh-my-bash`, `/etc/profile.d/oh-my-bash.sh` | `ls /usr/share/oh-my-bash` |
| `qtbase` | 6.12.1 | Qt's configure needs explicit switches | Qt6 Core, Gui, Widgets, Network under `/usr/lib` | `pkg-config --modversion Qt6Core` |
| `rust-bin` | 1.100.1 | prebuilt toolchain | `rustc`, `cargo`, `/usr/lib/cargo`, `/etc/profile.d/rust.sh` | `cargo --version` |
| `rustdesk-bin` | 1.5.5 | vendor `.deb`, unit replaced by a script | `/usr/share/rustdesk`, `/usr/bin/rustdesk`, init script | `rustdesk --version` |
| `ttf-dejavu` | 2.37 | prebuilt TTFs | `/usr/share/fonts/TTF` | `fc-list | grep -c DejaVu` |
| `ttf-liberation` | 2.1.5 | prebuilt TTFs | `/usr/share/fonts/TTF` | `fc-list | grep -c Liberation` |
| `virtualbox` | 7.2.22 | Oracle `.run`, module built on the target | `/opt/VirtualBox`, links, `vboxdrv` init script | `VBoxManage --version` |
| `wine-staging` | 11.23 | two tarballs, patch set applied | Wine under `/usr/lib/wine`, `/etc/wine.conf` | `wine --version` |
| `winetricks` | 20260125 | one shell script, nothing to compile | `/usr/bin/winetricks`, man page | `winetricks --version` |

Each of these also has its `post_install` and `post_remove` steps in its
`PKGBUILD` or a `.install` file: `dbus`, `lightdm`, `nvidia`, `broadcom-wl`,
`oh-my-bash`, and the fonts use one. pacman runs them inside the target.

## The ISO

`iso/mkiso.sh` is a separate program with its own state under `work/iso/`.

| Step | Function | Does | State line |
|---|---|---|---|
| check | `do_check` | verifies the host tools and the target | `check` |
| prepare | `do_prepare` | creates `work/iso/live/` and copies the rootfs | `prepare` |
| overlay | `do_overlay` | adds the live files over the copy | `overlay` |
| squashfs | `do_squashfs` | compresses the copy to `boot/rootfs.sfs` | `squashfs` |
| initramfs | `do_initramfs` | builds the live initramfs | `initramfs` |
| efi | `do_efi` | writes `bootx64.efi` into an 8 MiB FAT `efiboot.img` | `efi` |
| syslinux | `do_syslinux` | copies the BIOS boot loaders | `syslinux` |
| iso | `do_iso` | writes one hybrid image with `xorriso`, label `STORMFS` | `iso` |

- Writes: the ISO, `work/iso/.state`, `work/iso/logs/<step>.log`.
- Check: the last step prints the image path; the live `rc.local` finds the
  medium by the volume label `STORMFS`.
- Failure signs: a missing `xorriso`, `mksquashfs`, `grub-mkimage` or `mtools`
  stops at `check`; a full disk stops at `squashfs`.

## The Calamares preset

`./blfs.sh installer` runs two things, and they fail separately:

1. `build_group installer` — the `calamares` package, step `pkg:calamares`.
2. `calamares/install-preset.sh "$LFS"` — step `installer:preset`.

The preset script checks that `$LFS/etc` exists, checks that every file it needs
is in `blfs-scripts/calamares/`, replaces `/etc/calamares/{settings.conf,
branding,modules,scripts}`, verifies that `branding.desc` names the `storm`
component, and warns when a module config calls `systemctl`. It is idempotent:
run it again after you edit a module.

- Writes: `$LFS/etc/calamares`, and the step line.
- Check: `grep componentName /mnt/lfs/etc/calamares/branding/branding.desc`.
- Failure signs: exit 1 with `missing <file>` means the preset is incomplete;
  a warning about `systemctl` means a module would try to use systemd on a
  SysVinit system.

## What these notes do not cover

* They do not say that a step works. Nothing in this tree was built here.
* They do not list every manifest row. The tables have 63, 68, 140 and 22 rows;
  the recipe notes cover the 27 hand-written ones and the driver notes cover
  the rest as groups.
* They do not describe `lfs-scripts` stages beyond the hand-off in
  `./blfs.sh base`. The LFS (with pacman) book has its own appendix for that.
