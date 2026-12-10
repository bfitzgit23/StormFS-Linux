# Chapter 11: Basic System Configuration

The base system is installed but anonymous. It has no hostname, no
`/etc/fstab`, no keyboard layout, no network and no boot configuration. This
chapter sets those, following book chapters 9.2 to 9.4.

Two files carry most of the configuration, and both come from packages:

| File | Package | What it controls |
|---|---|---|
| `/etc/inittab` | `sysvinit` | runlevels and the first programs init starts |
| `/etc/sysconfig/rc.site` | `lfs-bootscripts` | boot logging, mount flags, hostname support |
| `/etc/fstab` | you | which filesystem mounts where |
| `/etc/hostname`, `/etc/hosts` | you | the machine's name |
| `/etc/sysconfig/ifconfig.*` | you | network interfaces |

The first two are installed by pacman and listed in `backup=()`, so pacman
keeps your edits when it upgrades the package. The rest are yours.

## Work inside the chroot

Every command in this chapter runs in the new system, so enter it first:

```sh
sudo chroot "$LFS" /usr/bin/env -i \
        HOME=/root TERM="$TERM" PS1='(lfs chroot) \u:\w\$ ' \
        PATH=/usr/bin:/usr/sbin \
        /bin/bash --login
```

From here on, `$LFS` does not exist: `/` is the new system.

## /etc/fstab

`/etc/fstab` is the first file to write, because the bootscripts mount the
filesystems before anything else starts. A simple layout:

```text
# file system    mount-point    type     options             dump  fsck
/dev/sda2        /              ext4     defaults            1     1
/dev/sda1        /boot          ext4     defaults            1     2
/dev/sda3        swap           swap     pri=1               0     0
proc             /proc          proc     nosuid,noexec,nodev 0     0
sysfs            /sys           sysfs    nosuid,noexec,nodev 0     0
devpts           /dev/pts       devpts   gid=5,mode=620      0     0
tmpfs            /run           tmpfs    defaults            0     0
devtmpfs         /dev           devtmpfs mode=0755,nosuid    0     0
```

Use the UUIDs from `blkid` instead of `/dev/sda2` if more than one disk is
attached. A wrong entry here is the most common reason a new system stops at
`Kernel panic` or drops to a maintenance shell.

Check it before you reboot:

```sh
mount -a
df -h | head
```

## Hostname

```sh
echo "stormfs" > /etc/hostname

cat > /etc/hosts << "EOF"
127.0.0.1  localhost.localdomain localhost
::1        localhost.localdomain localhost
EOF
```

The hostname is set by the bootscripts at boot; nothing else needs to read
`/etc/hostname` directly.

## /etc/sysconfig/rc.site

`lfs-bootscripts` installs `rc.site` with every setting commented out. Three
are worth turning on in a first system:

```ini
# print the boot messages one per line, with timestamps
IPROMPT="yes"

# mount /tmp as a tmpfs when the system has enough memory
#TMPFS_MOUNT="/tmp"

# extra options for every mount at boot
#MOUNT_OPTIONS="-o defaults"
```

The full file documents each variable in a comment above it. Read it instead of
guessing: every setting here changes how init behaves before you can log in.

## udev

`udev` from chapter 9 creates device nodes as the kernel finds hardware. Its
rules live in `/usr/lib/udev/rules.d/`, and local rules go in
`/etc/udev/rules.d/` with a number that sorts later:

```sh
ls /usr/lib/udev/rules.d | head
udevadm info --query=all --name=/dev/sda | head
```

The udev package in this tree is built from systemd's source with `-D
logind=false -D vconsole=false`, so it is the device manager only: it ships no
service manager and no unit files. `udevadm` is the tool to inspect it:

```sh
udevadm monitor
```

Leave that running in one terminal while you plug in a device, and it shows the
events the kernel sends and the rules that match.

## Services and the bootscripts

`lfs-bootscripts` installs the service scripts in `/etc/rc.d/init.d/` and the
runlevel links in `/etc/rc.d/rc*.d/`. A link named `S<nn><name>` starts a
service at runlevel N in numeric order; `K<nn><name>` stops it.

```sh
ls /etc/rc.d/init.d
ls /etc/rc.d/rc3.d
```

Start, stop and check a service with the `service` command:

```sh
service udev restart
service network status
service --status-all
```

The LFS bootscripts are plain shell. When a service does not start, read its
script and run it by hand with `sh -x`:

```sh
sh -x /etc/rc.d/init.d/checkfs
```

That prints every test the script makes, which is faster than reading the boot
messages a second time.

## Runlevels and /etc/inittab

`/etc/inittab` decides which runlevel init enters. The SysVinit package
installs the book's file, and one line chooses the default:

```text
id:3:initdefault:
```

Runlevel 3 is multi-user with networking and no display manager. Runlevel 5 is
the same plus a graphical login, which needs LightDM from `../blfs-pacman`;
until then, keep 3.

Each runlevel line runs one of the bootscripts:

```text
l0:0:wait:/etc/rc.d/rc 0
l1:S1:wait:/etc/rc.d/rc 1
l2:2:wait:/etc/rc.d/rc 2
l3:3:wait:/etc/rc.d/rc 3
```

`/etc/rc.d/rc N` runs the `S` links of runlevel N in order and stops on the
first failure. That is why a broken `rc.site` or `fstab` stops the boot: the
script that depends on it exits non-zero.

## Network

The bootscripts read one file per interface from `/etc/sysconfig/`. A static
address on `eth0`:

```sh
cat > /etc/sysconfig/ifconfig.eth0 << "EOF"
ONBOOT="yes"
IFACE="eth0"
SERVICE="ipv4-static"
IP="192.168.1.50"
GATEWAY="192.168.1.1"
PREFIX="24"
BROADCAST="192.168.1.255"
EOF
```

Each `/etc/sysconfig/ifconfig.<device>` file describes one interface, and
`service network start` brings up every one whose `ONBOOT` is `yes`. The
hostname lives in `/etc/sysconfig/network`:

```ini
HOSTNAME=stormfs
```

For DHCP the service is `dhcpcd` and the file keeps only `ONBOOT`, `IFACE` and
`SERVICE`; `dhcpcd` must be installed first, and it is not part of this base.

Test before you reboot:

```sh
service network start
ip addr show
ping -c 3 192.168.1.1
```

## The rest of the book's chapter 9

The book continues with the clock (`/etc/adjtime`, `hwclock`), the console
keymap, the locale (`/etc/profile`, `/etc/inputrc`) and the shell startup files.
None of them is required to boot, and all of them are easier to set on the
running system with `localectl`-style files by hand. Do them after the first
boot, when you can see the effect of each change.

## Check the configuration

```sh
cat /etc/inittab | grep initdefault
cat /etc/fstab
cat /etc/hostname
ls /etc/rc.d/rc3.d | head
service --status-all
```

When those five commands show what you expect, the system is ready for a kernel
and a bootloader.

> **Status:** the configuration files above follow the LFS book and the
> bootscripts this tree installs. No system was booted from them on the machine
> that wrote this book.
