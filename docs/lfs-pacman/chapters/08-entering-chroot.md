# Chapter 8: Entering the Chroot and Building More Temporary Tools

## The shape of chapter 7

Chapter 7 is two phases in one stage:

1. **Before the chroot.** Ownership, kernel file systems, the directory
   layout and the first files. The driver runs these four steps from the host,
   because the target has no working `/etc` and no package manager yet.
2. **Inside the chroot.** A shell starts with the target's own `PATH`, and
   every package after that is installed into the target without leaving it.

The step list is `steps/chapter07.order`. The driver does not run that list
blindly: it hard-codes the first phase, skips those names in the list, and
chooses a step script or a PKGBUILD for each remaining name.

## Before the chroot

Stage 2 starts like this:

```sh
mkdir -p "$LFS/sources/lfs-scripts"
cp -a "$HERE/steps" "$HERE/pkgs" "$HERE/files" "$LFS/sources/lfs-scripts/"
install -m755 "$HERE/files/mkpkg" "$LFS/usr/bin/mkpkg"
```

The target now holds its own copy of the driver's data and the `mkpkg` helper,
so a chroot command can build a package without the host.

### changingowner

The packages of chapter 6 were installed by your user, so their files belong to
that user. The system's files must belong to `root`:

```sh
chown --from lfs -R root:root $LFS/{usr,lib,var,etc,bin,sbin,tools}
chown --from lfs -R root:root $LFS/lib64      # x86_64 only
```

**Known gap in this tree.** The generated step contains markup from the book's
XML instead of the user name:

```sh
chown --from <userinput remap='user'>lfs</userinput> -R root:root $LFS/{usr,lib,var,etc,bin,sbin,tools}
```

That command fails. The intended form is the first one above, with `lfs` in
place of the markup. Replace `<userinput remap='user'>lfs</userinput>` with
`lfs` in `lfs-scripts/steps/chapter07/changingowner.sh` before stage 2, and
keep the edit in the host tree.

### kernfs

```sh
mkdir -pv $LFS/{dev,proc,sys,run}
mount -v --bind /dev $LFS/dev
mount -vt devpts devpts -o gid=5,mode=0620 $LFS/dev/pts
mount -vt proc proc $LFS/proc
mount -vt sysfs sysfs $LFS/sys
mount -vt tmpfs tmpfs $LFS/run
```

The device nodes and the pseudo file systems must exist before a build runs,
because `configure` scripts test them. Note that `_mountfs` in `lib/common.sh`
binds `/dev`, mounts `proc`, `sysfs` and a tmpfs on `/run`, and does **not**
mount `devpts`. The step does it. Both are needed.

### creatingdirs

The full FHS layout, minus anything a package will create later. A few of the
lines that matter most:

```sh
mkdir -pv /{boot,home,mnt,opt,srv}
mkdir -pv /etc/{opt,sysconfig}
mkdir -pv /var/{cache,local,log,mail,opt,spool}
ln -sfv /run /var/run
ln -sfv /run/lock /var/lock
install -dv -m 0750 /root
install -dv -m 1777 /tmp /var/tmp
```

`/var/run` and `/var/lock` are symlinks, not directories. Every SysVinit
script in chapter 9 writes its pid file under `/run`, and this line is what
makes the usual `/var/run/...` path work.

### createfiles

`/etc/passwd` and `/etc/group` are created here, before any package needs a
user. The list includes the account the package builder will use:

```text
pacman:x:102:102:Pacman Packaging User:/home/pacman:/bin/bash
```

```text
pacman:x:102:
```

The step also writes `/etc/hosts` and `/etc/mtab`, generates the C.UTF-8
locale, and adds a `tester` user for the book's test suites.

**Known gap in this tree.** The step ends with `exec /usr/bin/bash --login`,
which is the book's "enter the chroot" command pasted into the step. With
`exec` the shell of the step is replaced and the four lines after it never
run:

```sh
touch /var/log/{btmp,lastlog,faillog,wtmp}
chgrp -v utmp /var/log/lastlog
chmod -v 664 /var/log/lastlog
chmod -v 600 /var/log/btmp
```

Those files are needed by `login`, `last` and the boot scripts. Create them by
hand after the first chroot entry:

```sh
# touch /var/log/{btmp,lastlog,faillog,wtmp}
# chgrp -v utmp /var/log/lastlog
# chmod -v 664 /var/log/lastlog
# chmod -v 600 /var/log/btmp
```

## Inside the chroot

The book enters the chroot with a login shell:

```sh
chroot "$LFS" /usr/bin/env -i \
    HOME=/root                  \
    TERM="$TERM"                \
    PS1='(lfs chroot) \u:\w\$ ' \
    PATH=/usr/bin:/usr/sbin     \
    MAKEFLAGS="-j$(nproc)"      \
    TESTSUITEFLAGS="-j$(nproc)" \
    /bin/bash --login
```

`env -i` throws away the host's environment. That is the point: no `LDFLAGS`,
no `CC`, no `PATH` entry that points at the host. The driver uses a shorter
form, which runs one command and exits:

```sh
chroot "$LFS" /usr/bin/env -i \
    HOME=/root TERM=dumb PS1='(lfs chroot) # ' \
    PATH=/usr/bin:/usr/sbin MAKEFLAGS="-j$(nproc)" \
    /bin/sh -e -c "$1"
```

The `-e` matters: without it a failing `make` inside the chroot leaves the
step looking successful.

## The temporary tools of chapter 7

The step list continues with the tools the base build needs:

```text
gettext bison perl python texinfo util-linux bzip2 libgpg-error libassuan
npth libgcrypt libksba libtasn1 libffi zlib openssl gmp nettle libarchive
sqlite expat pkgconf wheel setuptools pip libcap fakeroot ninja meson curl
shadow pacman pacman-contrib tcl expect dejagnu
```

For each name the driver does one of two things:

```sh
if [ ! -f "$step" ]; then
        # No plain commands in the book: build it as a PKGBUILD.
        _chroot "mkpkg /sources/lfs-scripts/pkgs/$name"
        continue
fi
```

So a package with a step script runs the script; a package with only a
PKGBUILD is built by `mkpkg`. The result is the same: files appear in the
target, and from `pacman` on, they are recorded in the package database.

## Installing pacman

`steps/chapter07/pacman.sh` builds pacman with meson:

```sh
meson --prefix=/usr --buildtype=plain \
      -Dscriptlet-shell=/usr/bin/bash \
      -Dldconfig=/usr/bin/ldconfig \
      build
meson compile -C build
meson install -C build
```

`-Dscriptlet-shell=/usr/bin/bash` matters for every `.install` file of every
later package: pacman runs those scripts with `bash`, not `sh`.
`-Dldconfig=/usr/bin/ldconfig` names the tool that refreshes the library
cache, which is where the target keeps it.

Then the step installs the pacman hooks, minus the systemd ones:

```sh
rm -f pacman-hooks-20210910/hooks/*systemd*
rm -f pacman-hooks-20210910/hooks/dbus-reload.hook
rm -f pacman-hooks-20210910/scripts/*systemd*
```

It writes `/etc/pacman.conf` and `/etc/makepkg.conf`, makes the repository
directories, and runs `repo-add` once so pacman can find an empty database:

```sh
install -o root -g pacman -vdm2775 /srv/pacman/{repos,source,logs}/{Main,Extra}
repo-add /srv/pacman/repos/Main/Main.db.tar.gz
repo-add /srv/pacman/repos/Extra/Extra.db.tar.gz
pacman -Tv
pacman -Syu
```

**Known gap in this tree.** The step writes a configuration with two
repositories, `[Main]` and `[Extra]`. `mkpkg` uses a different one:

```sh
REPO=/srv/pacman/repos/lfs
DB=$REPO/lfs.db.tar.xz
```

and `files/pacman.conf` — the configuration the finished system keeps — has:

```sh
[lfs]
SigLevel = Optional TrustAll
Server = file:///srv/pacman/repos/lfs
```

Both names work; one of them must be in `/etc/pacman.conf` when `mkpkg` runs.
If a chapter 7 package is built as a PKGBUILD and pacman reports
`target not found`, add the `[lfs]` block to `/etc/pacman.conf` before it:

```sh
# mkdir -p /srv/pacman/repos/lfs
# repo-add /srv/pacman/repos/lfs/lfs.db.tar.xz
```

## mkpkg, in one page

`mkpkg` is the bridge between a PKGBUILD and the installed system:

```sh
mkpkg /sources/lfs-scripts/pkgs/<name>
```

What it does, in order:

1. creates the `pacman` user if it is missing,
2. copies the PKGBUILD into `/sources/<name>` and gives the tree to
   `root:pacman` with mode 2775, so the build user can write there,
3. runs `makepkg -L --nodeps --holdver -f` as `pacman`,
4. takes the newest `*.pkg.tar.*` (never the `.src.` one) from the build
   directory, copies it to `/srv/pacman/repos/lfs`, and runs `repo-add`,
5. runs `pacman -Syu --noconfirm` and then
   `pacman -S <name> --overwrite '*' -dd --noconfirm`,
6. keeps a copy of the PKGBUILD in `/srv/pacman/source/lfs`.

`--nodeps` tells `makepkg` not to check the dependency list; pacman checks it
at install time. `--holdver` stops `makepkg` from bumping `pkgrel`.
`--overwrite '*' -dd` lets a package replace files an earlier one owns; that
is required because this build installs packages in a different order from a
distribution.

## The end of chapter 7

At this point the target has a shell, a compiler that runs inside it, a
package manager, a repository, and the tools that chapter 8 needs to build
`glibc`, `gcc` and the rest as packages. Stage 2 continues without asking:

```text
==> chapter 8: basic system software
==> chapter 9: SysVinit and the LFS bootscripts
base system build complete
```

[Chapter 10](10-basic-system-software.md) covers that part.
