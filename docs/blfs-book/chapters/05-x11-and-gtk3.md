# Chapter 5: X11 and the GTK3 Stack

## Why this group comes second

XFCE, Firefox, Calamares and every GTK program link against libraries the LFS
base does not have: `glib-2.0`, `gtk+-3.0`, `x11`, `xrandr`, `dbus-1`,
`libnotify`. Without them the desktop build fails at `configure`, one package
at a time, with a message about a missing pkg-config module.

```sh
$ ./blfs.sh check
warn missing pkg-config modules: gtk+-3.0 xrandr dbus-1 libnotify
warn build the X11 and desktop stack first: './blfs.sh x11', then './blfs.sh desktop'
```

The `x11` group builds them in dependency order from `manifest/x11.conf`
(63 rows):

```text
util-macros, xorgproto, libXau, libXdmcp, xcb-proto, libxcb, xtrans, libX11, ...
pixman, libepoxy, expat, glib, libpng, freetype, fontconfig, ...
cairo, pango, gdk-pixbuf, atk, libxkbcommon, ...
libinput, xf86-input-libinput, xorg-server, ...
gtk3, libnotify, xcb-util*
```

Then two hand-written packages join the group:

* `dbus`, because the tarball alone leaves the system bus unable to start,
* `ttf-liberation` and `ttf-dejavu`, because `fontconfig` ships no fonts and
  every GTK label is an empty box without them.

## Build it

```sh
sudo ./blfs.sh x11
```

The group takes one to two hours on 8 cores. Each package is one step in
`state/build.state`; a failure stops the group and leaves the rest without a
state line:

```sh
tail -n 60 logs/pkg/libxcb.log
sudo ./blfs.sh x11        # skips what is ok, retries the failed package
```

## dbus

`pkgs/dbus` is hand-written for four reasons the manifest cannot express:

1. a `messagebus` user and group,
2. `/etc/machine-id` and `/var/lib/dbus/machine-id`,
3. a SysVinit script at `/etc/rc.d/init.d/dbus`,
4. `S22dbus` start links in runlevels 2, 3, 4 and 5.

Configure gets `--disable-systemd` explicitly. Without steps 1 and 2 the daemon
starts and then refuses every connection, and every desktop program reports:

```text
Failed to connect to socket /run/dbus/system_bus_socket
```

Check it after the group:

```sh
sudo chroot /mnt/lfs /etc/rc.d/init.d/dbus start
sudo chroot /mnt/lfs dbus-send --system --dest=org.freedesktop.DBus \
     --type=method_call --print-reply / org.freedesktop.DBus.ListNames
```

## Fonts

`fontconfig` 2.17.1 needs at least one family, or every window shows boxes:

```sh
ls /mnt/lfs/usr/share/fonts/liberation /mnt/lfs/usr/share/fonts/dejavu
sudo chroot /mnt/lfs fc-list | head
```

Both packages install TrueType files and a fontconfig snippet; nothing else is
needed. Add another family later by copying it into `/usr/share/fonts` and
running `fc-cache -f`.

## Nothing here needs systemd

Every recipe in this group configures its package without systemd integration.
That is not automatic: meson packages often enable it when they find it, so
`x11.conf` and the hand-written recipes pass the switch that turns it off. On a
SysVinit system, a package that installs a unit file and no init script is
simply not started at boot.

## What the group leaves out

* No Mesa and no libglvnd. Xorg runs with `--enable-glamor` and software
  rendering. Games and 3D applications need Mesa, which is a separate job.
* No Wayland compositor. `libxkbcommon` is built with `-Denable-wayland=false`.
* No display manager. LightDM comes with the `desktop` group
  ([Chapter 7](07-xfce-and-lightdm.md)).

## Verify before you continue

```sh
sudo chroot /mnt/lfs pkg-config --modversion glib-2.0 gtk+-3.0 x11 dbus-1
sudo chroot /mnt/lfs Xorg -version
```

If `pkg-config` finds none of them, you are outside the chroot or the group
stopped early. Both print a version or nothing; a version means the next group
can start.
