# Chapter 2: How to Build BLFS with pacman

This chapter is the whole build on one page. The next chapters explain each
step; this one is the order and the commands.

## The commands

Run everything from the repository root, where `lfs-scripts/` and
`blfs-scripts/` sit next to each other.

```sh
# 1. host tools: one command per distribution
# ./blfs-scripts/blfs.sh host --install

# 2. the base system, if you have not built it yet
# ./blfs-scripts/blfs.sh base 2

# 3. write the PKGBUILDs from the manifest tables
$ ./blfs-scripts/blfs.sh ports

# 4. the groups, in this order
# ./blfs-scripts/blfs.sh kernel
# ./blfs-scripts/blfs.sh drivers
# ./blfs-scripts/blfs.sh x11
# ./blfs-scripts/blfs.sh desktop
# ./blfs-scripts/blfs.sh extras
# ./blfs-scripts/blfs.sh qt6
# ./blfs-scripts/blfs.sh slfs
# ./blfs-scripts/blfs.sh installer

# 5. the initramfs, after the kernel and dracut exist
# ./blfs-scripts/blfs.sh initramfs

# 6. the ISO
# ./blfs-scripts/blfs.sh iso iso/stormfs-$(date +%Y%m%d).iso
```

`host` installs the build tools; `ports` writes files and needs no root
privileges; the group commands need root because they mount the target and run
`pacman` inside it.

On a multilib system add the 32-bit group between `x11` and `desktop`:

```sh
# MULTILIB=1 ./blfs-scripts/blfs.sh multilib
```

## One command for the whole build

```sh
# ./blfs-scripts/blfs.sh all /tmp/stormfs.iso
```

That runs, in order:

1. `host --install`,
2. `ports`,
3. the base stages, but only when `/mnt/lfs/usr/bin` is missing,
4. every group above,
5. `initramfs`,
6. the ISO.

It stops at the first failing package. That is deliberate: a failure early in a
group makes every later package in that group unreliable, and the log of the
first failure is the one you need.

Use `all` for a rebuild you trust, not for a first attempt. Read each group's
output the first time.

## The base stages

`blfs.sh base` hands the work to `../lfs-scripts/bootstrap.sh`, with the same
stage names:

| Stage | Runs as | What it does |
|---|---|---|
| `sources` | user | download and check every source of the LFS book |
| `1` | user | temporary toolchain (chapters 5 and 6) |
| `2` | root | chroot, temporary tools, chapter 8 and chapter 9 packages |
| `3` | root | rebuild chapter 8 with the system's own toolchain |
| `kernel` | root | build Linux 7.4-rc6 and install it in `/boot` |

```sh
$ ./blfs-scripts/blfs.sh base sources
$ ./blfs-scripts/blfs.sh base 1
# ./blfs-scripts/blfs.sh base 2
# ./blfs-scripts/blfs.sh base 3
# ./blfs-scripts/blfs.sh base kernel
```

`KERNEL=` selects another kernel; the default is `7.4-rc6`. The version rules are in
`../lfs-scripts/README.md`.

For a system that must also run 32-bit code:

```sh
# LFS_MULTILIB=1 ./blfs-scripts/blfs.sh base 2
```

That flag changes the gcc recipe to `--enable-multilib
--with-multilib-list=m32,m64`. It must be given to stage 2, because the gcc
built there is the one the 32-bit packages later use.

## The menu

With no argument, `blfs.sh` opens a menu:

```sh
$ ./blfs-scripts/blfs.sh
```

It uses `dialog`, then `whiptail`, and falls back to a numbered plain-text menu
when neither is installed, so it works over ssh. The menu entries are the same
commands as above, plus `status` and `clean`.

## What each command checks first

| Command | Refuses to run when |
|---|---|
| `ports` | a manifest table listed in `manifest/blfs.conf` is missing |
| a group | `$LFS` is not a system with `/usr/bin` inside |
| `multilib` | `MULTILIB` is not `1` |
| `initramfs` | `/usr/lib/stormfs/initramfs.sh` is not in the target |
| `iso` | host tools or `/boot/vmlinuz-*` are missing |
| `installer` | `pkgs/calamares` failed to build |

A refusal prints the command to run first. It does not try to fix the system
for you.

## Environment variables

| Variable | Default | Meaning |
|---|---|---|
| `LFS` | `/mnt/lfs` | the target root filesystem |
| `MULTILIB` | `0` | build the 32-bit runtime when `1` |
| `FORCE` | `0` | rebuild steps that are already `ok` |
| `KERNEL` | `7.4-rc6` | kernel for the base stage |
| `TUI` | auto | force `dialog`, `whiptail` or `plain` |

```sh
# FORCE=1 ./blfs-scripts/blfs.sh x11
```

That rebuilds every package of the group, even the ones marked `ok`.

## A first build, step by step

1. Mount the target and set `LFS`:

   ```sh
   # export LFS=/mnt/lfs
   # mount /dev/sdXN "$LFS"
   ```

2. Check the host:

   ```sh
   $ ./blfs-scripts/blfs.sh host
   ```

   Install what it lists, or let `--install` do it.

3. Build the base and reboot into it, following `../lfs-pacman`.

4. Write the recipes:

   ```sh
   $ ./blfs-scripts/blfs.sh ports
   ```

5. Build `kernel`, then `initramfs`. The system can boot without an initramfs
   when the root filesystem is a plain ext4 partition, but a laptop with LUKS
   or LVM cannot.

6. Build `x11`, then `desktop`. Stop there and log in on the console:
   `chroot "$LFS" dbus-launch startxfce4`.

7. Build the rest: `extras`, `qt6`, `slfs`, `installer`.

8. Build the ISO and boot it in a virtual machine.

## Next

[Preparing the Host and the Target](03-preparing-host.md) explains what must be
in place before step 1 and why the host tools matter.
