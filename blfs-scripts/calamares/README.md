# Calamares preset for StormFS

The installer configuration for this tree: LFS base, pacman packages,
SysVinit, XFCE, LightDM, GRUB on BIOS and UEFI.

`blfs-scripts/blfs.sh installer` builds the `calamares` package and then runs
`install-preset.sh <rootfs>`, which replaces `/etc/calamares/` in the target.
The live ISO uses the same preset, so the installer looks identical before and
after installation.

## Settings sequence

| Phase | Module | What it does |
|---|---|---|
| show | welcome | branding, disk/RAM checks |
| show | locale | language and time zone |
| show | keyboard | layout |
| show | partition | disk layout, LUKS, LVM, btrfs |
| show | users | user, root password, hostname |
| show | summary | final review |
| exec | partition | writes the layout |
| exec | mount | bind-mounts /proc, /sys, /dev, /run into the target |
| exec | unpackfs | unpacks `/run/stormfs/rootfs.squashfs` into the target |
| exec | machineid | new D-Bus machine id (no systemd id) |
| exec | fstab | `/etc/fstab`, `/etc/crypttab` |
| exec | locale, keyboard, localecfg, hwclock | locale files, keyboard rules, clock |
| exec | users | creates the accounts |
| exec | networkcfg | copies the live network settings |
| exec | shellprocess@pacman | optional extra packages with pacman |
| exec | displaymanager | LightDM, XFCE session |
| exec | shellprocess@sysv-services | `/etc/rc.d/rc*.d` links, runlevel 5 |
| exec | grubcfg | `/etc/default/grub` |
| exec | bootloader | `grub-install` for UEFI or BIOS, then `grub-mkconfig` |
| exec | shellprocess@initramfs | rebuilds an initramfs if the target has one |
| exec | removeuser | deletes the live account |
| exec | umount | unlocks and unmounts everything |
| show | finished | restart |

## Stock modules and custom scripts

Stock Calamares 3.3.14 modules do all of the work above. Calamares 3.3 has
`services-systemd` and `services-openrc` but no SysVinit equivalent, and no
pacman module, so those two steps are the stock `shellprocess` module with an
instance id:

| Instance | Script | Purpose |
|---|---|---|
| `shellprocess@pacman` | `scripts/pacman-target.sh` | `pacman --root <target> -S` from a list in `/etc/calamares/stormfs-packages.conf` |
| `shellprocess@sysv-services` | `scripts/sysv-enable.sh` | runlevel links for dbus, alsa, cups, bluetooth, network, lightdm |
| `shellprocess@initramfs` | `scripts/initramfs-rebuild.sh` | dracut or mkinitramfs, no-op when neither exists |

No C++ module is added, so the preset works with the unpatched Calamares
package.

## Files

| Path | Purpose |
|---|---|
| `settings.conf` | module sequence and branding name |
| `branding/storm/branding.desc` | product name, palette, window size |
| `branding/storm/show.qml` | slideshow, `slideshowAPI: 2` |
| `branding/storm/logo.png`, `welcome.png` | StormFS branding art: 512x512 bolt logo, 1280x720 welcome background |
| `modules/*.conf` | configuration for every module in the sequence |
| `scripts/*.sh` | helpers for the three shellprocess instances |
| `stormfs-packages.conf` | optional extra packages, empty by default |
| `stormfs-installer.desktop` | live session launcher |
| `install-preset.sh` | copies all of the above into a root filesystem |

## Coupling with the ISO

`unpackfs` reads `/run/stormfs/rootfs.squashfs`. The ISO builder must place the
compressed root filesystem there on the live medium. If it uses another path,
change `modules/unpackfs.conf` to match; nothing else refers to it.

## Branding

`branding.desc` is adapted from the StormOS branding file: same palette
(`#0a192f`, `#112240`, `#64ffda`, `#e6f1ff`), same window size, same
`welcomeStyleCalamares: false` and `welcomeExpandingLogo: true`, and the same
`uploadServer: type "none"`. The product strings say StormFS 1.0.

`componentName` must stay `storm`: it is the directory name Calamares looks
for. `install-preset.sh` checks that.
