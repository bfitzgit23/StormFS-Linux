# Chapter 7: XFCE and LightDM

## The group

`manifest/xfce.conf` lists 68 packages: the XFCE 4.20 core and the goodies set.

```text
xfce4-dev-tools, libxfce4util, xfconf, libxfce4ui, libxfce4windowing,
exo, garcon, thunar, xfce4-panel, xfce4-session, xfwm4, xfdesktop,
xfce4-settings, xfce4-appfinder, xfce4-power-manager, ...
plus the goodies: xfce4-terminal, mousepad, ristretto, xfce4-screenshooter,
thunar-archive-plugin, thunar-media-tags-plugin, xfce4-taskmanager, ...
```

Two hand-written packages finish the group:

* `lightdm` 1.32.0, the display manager,
* `lightdm-gtk-greeter` 2.0.9, its greeter.

## Build it

```sh
./blfs.sh check            # pkg-config modules from Chapter 5 must be present
sudo ./blfs.sh desktop
```

The group takes one to two hours. Nothing in it needs systemd; LightDM starts
from a SysVinit script, and the XFCE session starts from `~/.xsession` or from
LightDM's session file.

## Sessions and services

XFCE needs three things at login:

1. `dbus` running, so the session bus exists
   ([Chapter 5](05-x11-and-gtk3.md)),
2. `/etc/X11/xinit/xinitrc` or a LightDM session entry that starts
   `startxfce4`,
3. a display manager service link: `S30lightdm` in runlevel 5.

```sh
ls /mnt/lfs/usr/share/xsessions/xfce.desktop
ls /mnt/lfs/etc/rc.d/rc5.d/ | grep lightdm
```

The Calamares preset creates the `rc5.d` link on the installed system
([Chapter 11](11-calamares.md)). On a system you configured by hand:

```sh
sudo chroot /mnt/lfs ln -sf ../init.d/lightdm /etc/rc.d/rc5.d/S30lightdm
```

## The XFCE 4.20 and 4.21 mix

The goodies release independently of the core. A plugin may already be 4.21
while the core is 4.20. That is why the generated recipe looks at the unpacked
tree instead of trusting the manifest: 4.20 components use autotools and 4.21
components use meson, and one template covers both.

If a goodie fails to configure against 4.20, pin it to its last 4.20 release
instead of patching it. The manifest keeps the version, so the change survives
`./blfs.sh ports`.

## LightDM without systemd

LightDM's configure finds systemd through `pkg-config` when it is installed. It
is not installed here, so the build takes the plain path and installs its own
`/etc/rc.d/init.d/lightdm`. Check the script after the build:

```sh
sed -n '1,40p' /mnt/lfs/etc/rc.d/init.d/lightdm
```

The script starts `lightdm` with `--daemon` and stops it by pid. The greeter
reads `/etc/lightdm/lightdm-gtk-greeter.conf`; the StormFS preset sets the
background, the icon theme and the XFCE session as default.

## Autologin for the live ISO

The live system on the install ISO does not show a greeter. `iso/files/` ships a
`rc.local` that starts X directly as the `live` user, so the installer appears
without a login. Do not copy that file to an installed system.

## Verify

```sh
sudo chroot /mnt/lfs pkg-config --modversion libxfce4ui-2 libxfce4panel-2.0
sudo chroot /mnt/lfs startxfce4 --version
sudo chroot /mnt/lfs lightdm --version
```

To test the desktop without installing, use the ISO from
[Chapter 12](12-live-iso.md) and boot it in QEMU:

```sh
./iso-builder/run_qemu /tmp/stormfs.iso
```

## Common failures

**`Package requirements (libxfce4ui-2) were not met`**
The core is not built yet, or the version is wrong. Build the core rows first;
`./blfs.sh deps desktop` prints the order.

**A panel plugin builds but does not load**
Plugins are loaded by name from `/usr/lib/xfce4/panel/plugins`. A plugin built
against a newer `libxfce4panel` than the core was built against loads and then
disappears; pin the plugin version.

**LightDM starts, then exits at once**
Read `/var/log/lightdm/lightdm.log`. The usual cause is a missing greeter, or a
session file that points at a program that is not installed.
