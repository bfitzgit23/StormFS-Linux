# Chapter 8: Applications and Binary Packages

## The extras group

`manifest/blfs.conf` builds ten packages nobody compiles from source on a
desktop system:

| Package | Version | Kind |
|---|---|---|
| `firefox-bin` | 162.0 | Mozilla binary |
| `chromium-bin` | snapshot 1767915 | Chromium snapshot binary |
| `libreoffice-bin` | 26.8.3 | TDF binary bundle |
| `discord` | 1.0.173 | vendor `.deb` |
| `rustdesk-bin` | 1.5.5 | vendor `.deb` |
| `virtualbox` | 7.2.22 | Oracle `.run` |
| `wine-staging` | 11.23 | source, plus the staging patch set |
| `winetricks` | 20260125 | shell script |
| `gparted` | 1.8.0 | source |
| `mintstick` | master.mint27 | Linux Mint USB writer |

```sh
sudo ./blfs.sh extras
```

## Why binary packages are still packages

A vendor tarball dropped into `/opt` is invisible to the package manager: no
upgrade, no removal, no record. These recipes give it a package:

* the files are unpacked under `$pkgdir`, not into `/`,
* `options=('!strip')` keeps the binary intact,
* a `.desktop` file and an icon go in the usual places,
* a wrapper script in `/usr/bin` starts the program from its own directory,
* `depends` names the libraries the program needs at run time.

The result is `pacman -Ql firefox-bin` listing every file, and
`pacman -R firefox-bin` removing them all.

## Wine and multilib

`wine-staging` builds 64-bit Wine. 32-bit Windows programs also need the 32-bit
Wine build and 32-bit libraries:

* the multilib group ([Chapter 6](06-multilib.md)) provides the loader and the
  X client libraries,
* `lib32-glib` is in the set for Wine's MSI and shell code,
* the audio and 3D 32-bit libraries are not in the set, so 32-bit games that
  need ALSA or OpenGL fail at start.

If 32-bit programs matter to you, build those rows before Wine, not after.

## VirtualBox

The recipe runs Oracle's installer in a staging directory. Two things need the
target kernel:

* the kernel modules are built at install time from
  `/lib/modules/$(uname -r)/build` **inside the target**,
* the `vboxdrv` module must be loaded before `VirtualBox` starts.

Because the build runs in a chroot, `uname -r` reports the **host** kernel.
Never use `uname -r` in a recipe. The recipe reads the newest
`/lib/modules/*` directory instead.

```sh
sudo chroot /mnt/lfs depmod -a
sudo chroot /mnt/lfs modprobe vboxdrv
```

## Browsers and certificates

Firefox and Chromium ship their own certificate store, so they work without
`ca-certificates`. Anything that uses the system store does not:

```sh
ls /mnt/lfs/etc/ssl/certs/ca-certificates.crt
```

That file comes from the LFS base (`ca-certificates` is in the base order). If
it is missing, `curl` and `wget` fail with a certificate error, and so does the
package downloads themselves.

## Sandboxing without systemd

Chromium's sandbox needs user namespaces, not systemd. Firefox's content sandbox
uses the same kernel feature. Both work on this system when the kernel has
`CONFIG_USER_NS=y`; check with:

```sh
grep CONFIG_USER_NS /mnt/lfs/boot/config-$(ls /mnt/lfs/lib/modules | head -n1)
```

If it is not set, the browsers start with `--no-sandbox`, which is a decision
for a test system, not for a machine you use every day.

## Updates

Binary packages are pinned to a version. `firefox-bin` 162.0 does not update
itself; the manifest does. To move to a new release:

1. change the version and the URL in `pkgs/firefox-bin/PKGBUILD`,
2. compute the new sha256 and put it in `sha256sums`,
3. rebuild the group with `FORCE=1`.

That is slower than an in-browser updater, and it is the price of a package the
system can remove cleanly.

## What is not here

Office, browser and VM are the heavy ones, but a desktop needs more: a PDF
viewer, an image editor, a media player, an archive manager. SLFS
([Chapter 10](10-slfs.md)) covers many of them (imv, mpv, zathura, file-roller,
galculator). Add the rest as rows in a manifest of your own, or as recipes in
`pkgs/`.
