# Chapter 11: The Calamares Installer

## Build and install the preset

```sh
sudo ./blfs.sh installer
```

The group builds Calamares 3.3.14 from `pkgs/calamares`, then runs
`calamares/install-preset.sh "$LFS"`, which copies the settings tree to
`/etc/calamares` in the target. The script is idempotent: run it again and it
replaces the preset, never duplicates it.

## What the preset assumes

The preset is not the Calamares default. It assumes exactly this system:

| Choice | Value |
|---|---|
| package manager | pacman |
| init system | SysVinit |
| display manager | LightDM |
| session | XFCE |
| bootloader | GRUB, UEFI and BIOS |
| branding | the StormFS logo, colours and slideshow |

Change one of those and you edit the preset, not the binary.

## The module list

`calamares/settings.conf` runs, in order:

```text
welcome, locale, keyboard, partition, users, summary,
partition, mount, unpackfs, machineid, fstab, locale, keyboard,
localecfg, hwclock, users, networkcfg, shellprocess@pacman,
displaymanager, shellprocess@sysv-services, grubcfg, bootloader,
shellprocess@initramfs, removeuser, umount, finished
```

The first six collect answers. The second half does the install. `unpackfs`
unpacks the live root filesystem onto the new partition; everything after it
configures the unpacked system.

## The three steps that are not stock modules

Calamares has no module for "install packages with pacman", "enable SysVinit
services" or "rebuild the initramfs". Instead of writing a C++ module, the
preset uses the stock `shellprocess` module with an instance id and a helper
script:

| Instance | Script | What it does |
|---|---|---|
| `shellprocess@pacman` | `calamares/scripts/pacman-target.sh` | installs extra packages into the target with `pacman --root` |
| `shellprocess@sysv-services` | `calamares/scripts/sysv-enable.sh` | creates `/etc/rc.d/rc<level>.d/S<nn><svc>` links and sets `id:5:initdefault:` |
| `shellprocess@initramfs` | `calamares/scripts/initramfs-rebuild.sh` | rebuilds the target initramfs, exits 0 when there is none |

`pacman-target.sh` reads `calamares/stormfs-packages.conf`, which is empty by
default and therefore a no-op. Add one package name per line to install extras
on every new system.

`sysv-enable.sh` is what makes a network card, a display manager or a
Bluetooth stack actually start after install. Without it the system boots to a
console with no services.

## Testing the preset

You cannot test an installer by reading it. Three checks, cheapest first:

```sh
# 1. the YAML parses
python3 -c 'import yaml,sys; yaml.safe_load(open("calamares/settings.conf"))'

# 2. every module the settings name exists in the installed Calamares
sudo chroot /mnt/lfs calamares -d --debug --no-batch 2>&1 | head -40

# 3. the real thing: boot the ISO in QEMU and install to a virtual disk
./iso-builder/run_qemu /tmp/stormfs.iso --disk 20G
```

The third test is the only one that proves the preset. Use a virtual disk: the
partition module is a real partitioner.

## Branding

`calamares/branding/stormfs/` holds the logo, the welcome image, the stylesheet
and the slideshow. Sizes that matter:

| File | Size | Used on |
|---|---|---|
| `logo.png` | about 256x256 | the window icon and the first page |
| `welcome.png` | about 800x400 | the welcome page |
| `stylesheet.qss` | text | the whole installer |

A wrong size does not break the installer; it looks wrong. Check both images
after you change them.

## When the install finishes

Calamares runs `removeuser` (removes the live user) and `umount`. The new system
then boots with:

* the kernel from the live image and the initramfs rebuilt for it,
* XFCE as the session, LightDM as the greeter,
* the services the preset enabled, nothing more.

If the system boots to a console, the usual cause is a service that was never
enabled: log in as root and run the helper by hand:

```sh
/usr/lib/calamares/modules/shellprocess/sysv-enable.sh
```
