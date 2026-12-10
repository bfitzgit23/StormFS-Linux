# Chapter 9: The X11, XFCE and SLFS Groups

## X11 and the GTK3 stack

```sh
sudo ./apt.sh x11
```

63 packages from `manifest/x11.conf`, plus `dbus`. The order inside the group
is the dependency order:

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

68 packages: the XFCE 4.20 core and the goodies set. The generated ports pick
their own build system, so the 4.20 autotools components and the 4.21 meson
components both work from one template.

There is no display manager in this group: LightDM is a PKGBUILD-only recipe in
the pacman tree. Start the session by hand:

```sh
chroot /mnt/lfs dbus-launch startxfce4
```

Or install LightDM from `../blfs-scripts` and enable it with a SysVinit link:

```sh
ln -sf ../init.d/lightdm /etc/rc.d/rc5.d/S30lightdm
```

## Fonts

`fontconfig` ships no font files. Without a family, every GTK label is an empty
box. The font packages are PKGBUILD-only recipes, so on this tree install a
family by hand:

```sh
mkdir -p /usr/share/fonts/ttf
cp *.ttf /usr/share/fonts/ttf/
fc-cache -f
```

That is not a package, so `dpkg -S` will not know about it. The proper fix is a
`pkgs/ttf-liberation/build.sh` that copies the files into the staging tree and
packs them ([Chapter 4](04-apt-scripts-tree.md)).

## SLFS

```sh
sudo ./apt.sh slfs
```

140 packages from the shared `slfs.conf`. Their `depends` column comes from each
book page's Required block, so the group builds in a real order and pacman
checks nothing at install time.

Two things to know:

* The Rust packages need `cargo`. The SLFS group in the pacman tree puts
  `rust-bin` first; this tree does not have that recipe yet, so install Rust
  before the group or the first Rust package fails.
* Cargo fetches crates at build time. The build host needs network access, not
  just the target.

## What a full apt desktop still lacks

| Missing | Because |
|---|---|
| LightDM and its greeter | PKGBUILD-only recipes |
| fonts | PKGBUILD-only recipes |
| browsers, office, Wine, VirtualBox | PKGBUILD-only recipes |
| Qt6 | PKGBUILD-only recipe |
| Calamares | PKGBUILD-only recipe |
| kernel firmware and initramfs | PKGBUILD-only recipes |

The system is usable without them: XFCE, the X11 stack, 200-odd SLFS tools and
the 32-bit runtime all install. It is not an install-anything desktop until the
missing recipes are converted.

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
