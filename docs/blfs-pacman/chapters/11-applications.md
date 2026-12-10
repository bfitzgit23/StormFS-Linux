# Chapter 11: Applications and Vendor Bundles

## The extras group

```sh
# ./blfs.sh extras
```

Eleven packages. None of them is a plain `./configure && make`: each one is a
vendor bundle, a prebuilt tree, or a build with options that must be chosen by
hand. That is why every one of them is a PKGBUILD in `pkgs/` and not a row in
a manifest.

| Package | Version | Kind | Installs to |
|---|---|---|---|
| firefox-bin | 162.0 | Mozilla tarball | `/opt/firefox` |
| chromium-bin | r1767915 | snapshot zip | `/opt/chromium` |
| libreoffice-bin | 26.8.3 | TDF bundle | `/usr/lib/libreoffice` |
| wine-staging | 11.23 | source + patch set | `/opt/wine-staging` |
| winetricks | 20260125 | one shell script | `/usr/bin/winetricks` |
| virtualbox | 7.2.22 | Oracle `.run` | `/opt/VirtualBox` |
| gparted | 1.8.0 | source | `/usr/sbin/gparted` |
| mintstick | master.mint27 | Python program | `/usr/lib/mintstick` |
| discord | 1.0.173 | vendor `.deb` | `/usr/share/discord` |
| rustdesk-bin | 1.5.5 | vendor `.deb` | `/usr/share/rustdesk` |
| oh-my-bash | 94c2977 | shell framework | `/usr/share/oh-my-bash` |

## Why these are vendor builds

The BLFS book builds Firefox from source: about 45 minutes, 5 GB of RAM and a
Rust toolchain that must match Mozilla's. The binaries here are the official
Mozilla build, the Chromium snapshot and the TDF LibreOffice bundle. They carry
their own libraries, their own fonts and their own signature, and they are
what a distribution ships when it does not want to own a browser build.

The trade is that you do not compile them, so a library they link against can
be missing without the build saying a word. See "Missing run-time libraries"
below.

## Firefox

The tarball unpacks to a self-contained tree, so it goes to `/opt/firefox`.
The recipe adds two symlinks, because scripts and `.desktop` files on other
distributions use both names:

```sh
# ls -l /usr/bin/firefox /usr/bin/firefox-bin
/usr/bin/firefox     -> /opt/firefox/firefox
/usr/bin/firefox-bin -> /opt/firefox/firefox
```

It also installs `/usr/share/applications/firefox.desktop` and the 128x128
icon. Mozilla publishes only a SHA-512 sum for this file, so the PKGBUILD uses
`sha512sums=()` and makepkg checks that instead of a sha256.

## Chromium

The snapshot is a zip. The recipe unpacks it to `/opt/chromium`, installs two
launchers (`chromium` and `chromium-browser`), the icon and the `.desktop`
file, and keeps the sandbox helper setuid:

```sh
# ls -l /opt/chromium/chrome_sandbox
-rwsr-xr-x 1 root root ... /opt/chromium/chrome_sandbox
```

Without that mode bit Chromium refuses to start unless you pass
`--no-sandbox`, which you should not do on a desktop that runs a browser.

## LibreOffice

The TDF bundle is a set of `.deb` files inside one archive. The recipe unpacks
their `data.tar.*` members straight into the package directory, so the result
lands where upstream puts it: `/usr/lib/libreoffice`, `/usr/share/libreoffice`
and `/usr/bin/soffice`. It does not run the bundle's own `DEBS/install`
script, which would call `dpkg` inside a pacman system.

## Wine and winetricks

Wine 11.23 builds from the Wine tarball plus the Staging patch set:

```sh
$ ./staging/patchinstall.py --all
$ ./configure --prefix=/usr --enable-archs=x86_64 ...
```

`--enable-archs=x86_64` builds 64-bit only. A 32-bit Windows program needs the
32-bit Wine libraries, which need the multilib runtime from chapter 9 and a
Wine build made for it; this recipe does not do that.

`winetricks` is a single shell script. It is packaged because it belongs to the
package manager, not because it needs a build. The recipe checks the shebang
and runs `sh -n` on it before it installs to `/usr/bin`.

## VirtualBox

Oracle ships one `.run` file. It is self-extracting, so the recipe extracts it
instead of running the installer:

```sh
sh VirtualBox-7.2.22-175245-Linux_amd64.run --extract --target vbx --nox11
```

`install.sh` inside it insists on building the kernel module against the
*running* kernel, which during a chroot build is the host's. The recipe copies
the tree to `/opt/VirtualBox` and leaves the module to the target:

```sh
# /opt/VirtualBox/vboxdrv.sh setup
```

That is the same command the SysV script runs. The package installs
`/etc/rc.d/init.d/vboxdrv` and links `S60vboxdrv` into runlevels 2 to 5, so the
module is built on the first boot after a kernel update and `service vboxdrv
restart` rebuilds it later. `post_install` creates the `vboxusers` group.

## gparted, mintstick, Discord, RustDesk, oh-my-bash

* `gparted` 1.8.0 is a normal autotools build of the GTK partition editor. It
  needs the gtkmm stack, which is not in any table here; see below.
* `mintstick` is a Python program from Linux Mint. The recipe copies the Python
  package, the polkit policy and the `.desktop` files, and fixes the polkit
  path the way the PKGBUILD does.
* `discord` and `rustdesk-bin` are vendor `.deb` files. The recipe unpacks them
  into `/usr/share/discord` and `/usr/share/rustdesk`, drops anything that only
  systemd uses (`/etc/apparmor.d`, units, tmpfiles, sysusers), and gives
  RustDesk a SysVinit script because its own unit is the only way it starts on
  systemd.
* `oh-my-bash` is shell configuration. It installs to `/usr/share/oh-my-bash`
  and its `post_install` adds the source block to `/etc/skel/.bashrc`, so a new
  user gets it; `post_remove` takes the block out again.

## Missing run-time libraries

A vendor package installs even when a library it needs is absent. The build
never links it, so nothing fails at install time. The program fails when you
start it:

```sh
# ldd /opt/firefox/firefox | grep 'not found'
# ldd /opt/chromium/chrome | grep 'not found'
```

The packages below need libraries that no table in this tree lists. Install
them from the BLFS book before you use the program:

| Package | Needs |
|---|---|
| firefox-bin, chromium-bin | NSS and NSPR (BLFS ch. 17) |
| virtualbox | libcap, procps |
| rustdesk-bin | libva, gstreamer, libpulse, alsa-lib, xdotool |
| winetricks | cabextract, unzip |
| gparted | gtkmm3, glibmm, atkmm, pangomm, cairomm, libsigc++, parted, udisks2, polkit, librsvg |
| mintstick | pygobject3, p7zip, xdg-utils |

The PKGBUILD `depends` arrays name only what this tree packages. A dependency
on something that does not exist in the target would make `pacman -S` refuse
the whole group.

## Disk

These packages are large. LibreOffice, Firefox and Chromium together add about
1 GB to `/srv/pacman/repos/lfs`, and the built packages stay there after the
install. If the target is tight on space, build the group with the applications
you want:

```sh
# pacman -S firefox-bin
```

`blfs.sh extras` builds all eleven and stops at the first failure. To skip one,
comment its line in `manifest/blfs.conf` and run `./blfs.sh ports` again.

> **Not verified:** no application in this group was downloaded, unpacked or
> started. The install paths, symlinks and `.desktop` files come from the
> PKGBUILDs and their sources were not opened here.
