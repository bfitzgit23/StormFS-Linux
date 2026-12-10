# Chapter 10: XFCE and LightDM

## The desktop group

The desktop group is the point where the system stops being a console and
starts being a desktop. It builds 70 packages:

```text
68 rows of manifest/xfce.conf   XFCE 4.20 core, then the goodies
lightdm 1.32.0                  the display manager
lightdm-gtk-greeter 2.0.9       the login screen LightDM draws
```

```sh
# ./blfs.sh desktop
```

The driver builds them in the order `group_members desktop` prints, which is
the order of `manifest/blfs.conf` and, inside the XFCE table, the order the
entries depend on each other. A group stops at the first failure, so a missing
library shows up as one failed package, not seventy.

## XFCE 4.20 core

The first 17 rows are the 4.20 series, pinned to the release BLFS ships:

| Package | Version | What it is |
|---|---|---|
| libxfce4util | 4.20.1 | base library and the Xfce config API |
| xfconf | 4.20.0 | the settings daemon every component talks to |
| libxfce4ui | 4.20.2 | widgets, dialogs and the session client API |
| libxfce4windowing | 4.20.7 | X11 and Wayland windowing abstraction |
| exo | 4.20.0 | helper library and the preferred-application store |
| garcon | 4.20.0 | menu library and the `.desktop` menu |
| thunar | 4.20.10 | the file manager |
| thunar-volman | 4.20.0 | removable media handling for Thunar |
| tumbler | 4.20.2 | thumbnail service |
| xfce4-appfinder | 4.20.0 | application launcher |
| xfce4-dev-tools | 4.20.0 | build helpers the other components use |
| xfce4-panel | 4.20.8 | the panel and its plugins host |
| xfce4-power-manager | 4.20.1 | power, brightness and lid handling |
| xfce4-session | 4.20.4 | the session manager |
| xfce4-settings | 4.20.5 | settings dialogs |
| xfdesktop | 4.20.3 | desktop background and icons |
| xfwm4 | 4.20.0 | the window manager |

`xfce4-session` and `xfwm4` are the two that matter for a login: the session
manager starts the window manager, the panel and the settings daemon.

## The goodies

The other 51 rows are the goodies set. They are not one release: each package
has its own version number, so the table pins each to the newest release of
its own series. Some examples:

| Package | Version |
|---|---|
| catfish | 4.20.1 |
| gigolo | 0.6.0 |
| mousepad | 0.7.0 |
| orage | 4.21.0 |
| parole | 4.20.0 |
| ristretto | 0.14.0 |
| xfburn | 0.8.0 |
| xfce4-dict | 0.8.10 |
| xfce4-notifyd | 0.9.7 |
| xfce4-panel-profiles | 1.1.1 |
| xfce4-screensaver | 4.20.2 |
| xfce4-screenshooter | 1.11.4 |
| xfce4-taskmanager | 1.6.0 |

The full list with URL and sha256 for every entry is `manifest/xfce.conf`.

## One template, two build systems

The XFCE rows are not hand-written PKGBUILDs. `./blfs.sh ports` writes one for
each row from the manifest, and the generated `build()` picks the build system
the tarball ships:

```sh
# in the generated PKGBUILD
if [ -f meson.build ] && [ ! -x configure ]; then
	meson setup build --prefix=/usr --sysconfdir=/etc \
		--localstatedir=/var --buildtype=release $confs
	ninja -C build
else
	./configure --prefix=/usr --sysconfdir=/etc \
		--localstatedir=/var $confs
	make
fi
```

That is why the 4.20 autotools components and the newer meson ones (orage
4.21.0, for example) both build from the same template. Regenerate after you
change a row:

```sh
$ ./blfs.sh ports
$ ./blfs.sh deps desktop | head
```

## Check the prerequisites first

```sh
$ ./blfs.sh check
```

That runs `pkg-config --exists` inside the target for `glib-2.0`, `gtk+-3.0`,
`x11`, `xrandr`, `dbus-1` and `libnotify`, and names what is missing. A missing
module here means the desktop build stops at configure, one package at a time,
with a longer version of the same message. Build the x11 group first.

## LightDM

LightDM is the display manager: the program that starts, draws the login
screen through a greeter, and starts the session you choose. The package
installs:

| Path | Contents |
|---|---|
| `/usr/sbin/lightdm` | the daemon |
| `/etc/rc.d/init.d/lightdm` | the SysVinit script |
| `/etc/lightdm/lightdm.conf` | seats, greeter, sessions |
| `/etc/lightdm/users.conf` | which users the greeter lists |
| `/var/lib/lightdm`, `/var/log/lightdm` | state and logs |

It is configured with the same options the BLFS page uses:

```sh
./configure --prefix=/usr \
	--libdir=/usr/lib \
	--sysconfdir=/etc \
	--localstatedir=/var \
	--with-greeter-user=lightdm \
	--with-greeter-session=lightdm-gtk-greeter \
	--disable-tests
```

`--with-greeter-user=lightdm` makes the daemon drop privileges before it runs
the greeter. The `lightdm` group and user do not exist after a plain
`make install`, so the package's `post_install` creates them:

```sh
getent group lightdm || groupadd -r lightdm
getent passwd lightdm ||
	useradd -r -g lightdm -d /var/lib/lightdm -s /bin/false lightdm
chown lightdm:lightdm /var/lib/lightdm /var/log/lightdm
chmod 700 /var/lib/lightdm
```

Both configuration files are in the PKGBUILD's `backup=` array, so pacman
leaves your edits alone on upgrade and writes the new file as `.pacnew`.

## The greeter

LightDM alone starts and shows a blank screen: it has no way to draw a login
box. The greeter is a separate program. `lightdm-gtk-greeter` 2.0.9 builds
with autotools (`--disable-doc`) and installs:

```text
/usr/sbin/lightdm-gtk-greeter
/usr/share/xgreeters/lightdm-gtk-greeter.desktop
/etc/lightdm/lightdm-gtk-greeter.conf
```

The configuration sets the theme, the font, the background and the indicators:

```text
[greeter]
theme-name = Adwaita
icon-theme-name = hicolor
font-name = Sans 10
xft-antialias = true
background = #0a192f
default-user-image = #avatar-default
indicators = ~host;~spacer;~clock;~spacer;~session;~power
```

The background matches the Calamares branding, so the login screen and the
installer look like the same system.

## Start LightDM at boot

The LFS bootscripts start a service by the name of its link in
`/etc/rc.d/rc<level>.d`. For runlevel 5:

```sh
# ln -s ../init.d/lightdm /etc/rc.d/rc5.d/S90lightdm
```

Then make runlevel 5 the default in `/etc/inittab`:

```text
id:5:initdefault:
```

Check it without a reboot:

```sh
# service lightdm start
# service lightdm status
```

`lightdm` is also the first entry in the Calamares `displaymanager` module, so
an installed system gets the same link.

## Before LightDM worked

You do not need a display manager to run XFCE. From a console:

```sh
$ startxfce4
```

If the session starts without a bus, `dbus-launch` gives it one:

```sh
$ dbus-launch startxfce4
```

For a single-user machine that is enough. An `~/.xinitrc` with one line makes
`startx` do the same thing:

```sh
#!/bin/sh
exec startxfce4
```

## What to look at when it fails

A LightDM that starts to a black screen usually has a greeter problem, not a
daemon problem:

```sh
# tail -n 40 /var/log/lightdm/lightdm.log
# ls /usr/share/xgreeters/
# grep greeter-session /etc/lightdm/lightdm.conf
```

The `greeter-session` value must name a file in `/usr/share/xgreeters/`
without the `.desktop` suffix. `lightdm-gtk-greeter` is the default here.

Each package in the group is one step in `state/build.state`:

```text
pkg:xfce4-session=ok
pkg:lightdm=ok
pkg:lightdm-gtk-greeter=ok
```

A package with no line never ran, because the group stopped before it.

> **Not verified:** this group was not built, LightDM was not started and no
> login screen was seen. The recipes are the book's commands wrapped in a
> PKGBUILD; the user creation, the boot link and the greeter configuration are
> written from the BLFS page and not from a run.
