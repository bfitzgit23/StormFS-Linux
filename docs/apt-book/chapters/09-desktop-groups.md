# Chapter 9: The X11, Desktop, Extras, Qt6 and SLFS Groups

## X11 and the GTK3 stack

```sh
sudo ./apt.sh x11
```

63 packages from `manifest/x11.conf`, plus `dbus` and the two font families. The
order inside the group is the dependency order:

```text
util-macros, xorgproto, libXau, libXdmcp, xcb-proto, libxcb, xtrans, libX11,
libXext, libXrender, libXfixes, libXi, libXtst, libXrandr, libXcursor, ...
libdrm, pixman, libepoxy, expat, glib, libpng, freetype, fontconfig, ...
cairo, pango, gdk-pixbuf, atk, libxkbcommon, ...
libinput, xf86-input-libinput, xorg-server, gtk3, libnotify, xcb-util*
```

`dbus` is hand-written, because the tarball alone has no `messagebus` user, no
machine-id and no SysVinit script. Its postinst creates the user and the
machine-id, and links `S22dbus` into runlevels 2-5. Without it the system bus
never starts and every desktop program fails with:

```text
Failed to connect to socket /run/dbus/system_bus_socket
```

## Check the prerequisites

```sh
./apt.sh check
```

That runs `pkg-config --exists` in the target for `dbus-1`, `glib-2.0`,
`gtk+-3.0`, `x11`, `xrandr` and `libnotify`, and names what is missing. A
missing module here means the XFCE build fails at configure, one package at a
time, with a longer version of the same message.

## XFCE

```sh
sudo ./apt.sh desktop
```

68 packages: the XFCE 4.20 core and the goodies set, then LightDM. The
generated ports pick their own build system, so the 4.20 autotools components
and the 4.21 meson components both work from one template.

LightDM is a hand-written recipe: it needs a `lightdm` user, `/etc/lightdm/*.conf`
and a SysVinit script, none of which the tarball installs. Enable it with a
SysVinit link and runlevel 5 as the default:

```sh
ln -sf ../init.d/lightdm /etc/rc.d/rc5.d/S90lightdm
```

The greeter is the next package in the group: `lightdm-gtk-greeter` 2.0.9
installs `/usr/share/xgreeters/lightdm-gtk-greeter.desktop` and
`/etc/lightdm/lightdm-gtk-greeter.conf`, and its `postinst` tells you when
`greeter-session` in `lightdm.conf` names something else. Without a display
manager, start the session from a console:

```sh
chroot /mnt/lfs dbus-launch startxfce4
```

## Fonts

`fontconfig` ships no font files. Without a family, every GTK label is an empty
box. `ttf-liberation` and `ttf-dejavu` are hand-written recipes in the `x11`
group: each unpacks a prebuilt release, copies the TTFs to
`/usr/share/fonts/TTF` and packs them. Their `postinst` and `postrm` run
`fc-cache -f`, so a family appears as soon as it installs.

```sh
chroot /mnt/lfs dpkg -L ttf-dejavu | head
chroot /mnt/lfs fc-list | grep -ci dejavu
```

## Qt6

```sh
sudo ./apt.sh qt6
```

One package, `qtbase`: Qt6 Core, Gui, Widgets and Network. The recipe calls Qt's
`configure` script with explicit switches (`-no-opengl`, `-openssl-linked`,
`-system-sqlite`, `-dbus-linked`), so the result does not depend on what the
build machine happens to have installed. Full Qt6 is 14 SBU; this module is
about 2-3 h on a fast machine.

## SLFS

```sh
sudo ./apt.sh slfs
```

Three prebuilt toolchains first, then 140 packages from the shared `slfs.conf`:

```text
go-bin 1.27.5, jdk-bin 17.0.21.1, rust-bin 1.100.1, then the table
```

The `depends` column of each table row comes from that book page's Required
block, so the group builds in a real order and dpkg checks nothing at install
time.

Cargo fetches crates at build time. The build host needs network access, not
just the target.

## Extras

```sh
sudo ./apt.sh extras
```

Eleven hand-written recipes: Firefox 162, Chromium r1767915, LibreOffice 26.8.3,
Wine 11.23, winetricks, VirtualBox 7.2.22, gparted 1.8.0, mintstick, Discord,
RustDesk and oh-my-bash. They are vendor bundles or builds with their own
options, so each keeps the extraction and install layout of its PKGBUILD and
packs the result with `deb_pack`.

Sizes are the reason this group is optional: `libreoffice-bin`,
`firefox-bin` and `chromium-bin` add about 1 GB to the repository.

## Recipes that need BLFS packages first

Seven recipes need libraries that no table in either tree lists. Install those
from the BLFS book before you build the recipe, or the build stops at the first
missing `pkg-config` module:

| Recipe | Needs first |
|---|---|
| `lightdm` | Linux-PAM, libgcrypt, polkit, libxklavier, libXaw |
| `calamares` | KDE Frameworks, yaml-cpp, kpmcore, boost, parted, polkit-qt |
| `gparted` | gtkmm3, glibmm, atkmm, pangomm, cairomm, libsigc++, parted, udisks2, polkit, librsvg |
| `firefox-bin`, `chromium-bin` | NSS and NSPR (BLFS ch. 17) |
| `virtualbox` | libcap, procps |
| `rustdesk-bin` | libva, gstreamer, libpulse, alsa-lib, xdotool |
| `winetricks` | cabextract, unzip |

A vendor package installs even without them; it fails at launch instead. That is
why every `Depends` line names only what this tree packs.

## Verify a group

```sh
chroot /mnt/lfs dpkg -l | grep -c '^ii'
chroot /mnt/lfs dpkg -L glib | head
chroot /mnt/lfs pkg-config --modversion gtk+-3.0
chroot /mnt/lfs ldd /usr/bin/xfce4-panel | grep 'not found'
```

`ldd` printing `not found` is a missing run-time library: the recipe needs
another `Depends` entry. Add it to the row, run `./apt.sh ports`, and install
the dependency before the package.
