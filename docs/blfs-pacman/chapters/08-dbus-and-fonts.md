# Chapter 8: D-Bus and the Fonts

Three packages in the `x11` group are not table rows: `dbus`, `ttf-liberation`
and `ttf-dejavu`. Each one needs something a `./configure && make install`
does not do.

## D-Bus

`dbus` 1.16.6 is the message bus. Almost every desktop program uses it:
XFCE, LightDM, Calamares, notification daemons and every GTK3 application that
talks to another process.

The tarball installs the daemon and its libraries. It does not install the four
things that make the bus start at boot:

1. the `messagebus` user and group,
2. `/etc/machine-id` and the older `/var/lib/dbus/machine-id`,
3. the SysVinit script `/etc/rc.d/init.d/dbus`,
4. the start and stop links in `/etc/rc.d/rc<level>.d/`.

Without them the system boots, the desktop starts, and the first program that
asks for the bus fails:

```text
Failed to connect to socket /run/dbus/system_bus_socket
```

That message is the reason `dbus` is hand-written. The recipe does the four
steps in `dbus.install`, the install script that pacman runs in the target.

### The user and group

```sh
groupadd -g 18 messagebus
useradd -r -u 18 -g messagebus -d /run/dbus -s /bin/false \
	-c "D-Bus system bus" messagebus
```

18 is the id the distributions use. If it is taken, the script falls back to a
free system id (`groupadd -r`), because pacman must not fail an install over a
number.

### The machine-id

`/etc/machine-id` is 32 hex characters, made once per machine. The old path
`/var/lib/dbus/machine-id` becomes a symlink to it, so both readers agree:

```sh
ln -sf ../../../etc/machine-id /var/lib/dbus/machine-id
```

`dbus-uuidgen` makes the id when it is available, and `od -An -N16 -tx1
/dev/urandom` does the same job without it.

### The service

The recipe writes `/etc/rc.d/init.d/dbus` and enables it in the multiuser
runlevels:

```text
rc2.d/S22dbus  rc3.d/S22dbus  rc4.d/S22dbus  rc5.d/S22dbus
rc0.d/K78dbus  rc1.d/K78dbus  rc6.d/K78dbus
```

Start it now, or reboot:

```sh
# /etc/rc.d/init.d/dbus start
# /etc/rc.d/init.d/dbus status
```

A running bus has a socket:

```sh
# ls -l /run/dbus/system_bus_socket
srwxrwxrwx 1 messagebus messagebus 0 ... /run/dbus/system_bus_socket
```

### No systemd

`configure` is told so explicitly, and no unit file is shipped. If a future
version of dbus starts a systemd unit by itself, the recipe's `package()`
removes it; the SysV script is the only way the bus starts here.

## Fonts

`fontconfig` is a library with a configuration system and no font files. A
system with it and nothing else draws an empty box wherever a label should be.
Two families are enough for the desktop:

| Package | Version | What it gives |
|---|---|---|
| `ttf-liberation` | 2.1.5 | Sans, Serif, Mono with Arial, Times New Roman, Courier metrics |
| `ttf-dejavu` | 2.37 | DejaVu Sans, Serif, Mono, plus extra symbols and box drawing |

DejaVu Sans is what GTK and XFCE pick when a program asks for "Sans" and
nothing else is configured. Liberation is what most pages are laid out for,
because its letters have the same widths as the Microsoft families.

Both recipes are short:

```sh
install -d "$pkgdir/usr/share/fonts/TTF"
for f in *.ttf; do
	install -m644 "$f" "$pkgdir/usr/share/fonts/TTF/"
done
```

The tarballs hold the finished TTFs, not source: the Liberation source tree
needs fontforge to produce them, so the recipe downloads the release asset with
the file id in the URL.

### The font cache

A font that is on disk but not in the cache may not be found. Both packages
ship an install script that refreshes it on every install, upgrade and removal:

```sh
fc-cache -f >/dev/null 2>&1 || true
```

Check the result:

```sh
# fc-list | grep -c dejavu
# fc-match sans
DejaVuSans.ttf: "DejaVu Sans" "Book"
```

`fc-match sans` naming DejaVu is the sign that the chain works: fontconfig is
installed, it can read a font, and it picked one for the generic name.

## Building them

They are part of the `x11` group, so:

```sh
# ./blfs-scripts/blfs.sh x11
```

builds them in the same run, after the X libraries and before the desktop. To
rebuild only the fonts after an upgrade of one family:

```sh
# FORCE=1 ./blfs-scripts/blfs.sh x11
```

That rebuilds the whole group. There is no per-package command; use
`state/build.state` to see what the driver thinks is done.

## What goes wrong

| Symptom | Cause |
|---|---|
| `dbus: command not found` inside the target | the package did not install, check `logs/pkg/dbus.log` |
| a program starts but cannot reach the bus | the service is not running: `/etc/rc.d/init.d/dbus start` |
| the same socket error after a reboot | the `S22dbus` link is missing, or runlevel 5 is not the default in `/etc/inittab` |
| empty boxes in a GTK label | no family installed, or `fc-cache` did not run |
| `fc-list` prints nothing | `fontconfig` is missing or `/etc/fonts/fonts.conf` does not list `/usr/share/fonts` |

## Next

[Multilib: the 32-bit Runtime](09-multilib.md) adds the 32-bit half.
