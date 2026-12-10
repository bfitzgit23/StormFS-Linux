# Chapter 14: Troubleshooting

## Read the right log first

A group stops at the first failing package. Everything after it has no state
line, so "the group failed but the last log looks fine" means the failure is
earlier:

```sh
./blfs.sh status | grep -v ' ok '
tail -n 60 logs/pkg/<name>.log
```

The tail of the log is what `blfs.sh` prints when a step fails. `grep -i error`
over the whole file finds the first real error; the last lines are often a
`make` summary that repeats it.

## The errors you will actually meet

**`Package requirements (gtk+-3.0) were not met`**
The graphics stack is incomplete. `./blfs.sh check` names the missing modules.
Build `x11` before `desktop`; do not install a distribution's `gtk3` into the
target.

**`ERROR: One or more files did not pass the validity check`**
A sha256 mismatch. Three causes: upstream replaced the tarball (update the hash
in the manifest), the download is truncated (delete it from `cache/`), or a
generated PKGBUILD was edited by hand (edit the manifest and run
`./blfs.sh ports`).

**`error: target not found: <name>`**
`mkpkg` adds the package to the local repository before installing it. This
error means the build never finished or `repo-add` did not run. Read
`logs/pkg/<name>.log`.

**`/usr/lib/libfoo.so exists in filesystem`**
Two packages ship the same file. `pacman -Qo /usr/lib/libfoo.so` names the
current owner. If nobody owns it, remove it and rebuild; if another package owns
it, this recipe must not ship that file.

**`cannot find -lgcc` from `gcc -m32`**
The base gcc has no multilib. Rebuild it with
`--enable-multilib --with-multilib-list=m32,m64` ([Chapter 6](06-multilib.md)).

**`mount: /mnt/lfs/dev: target is busy`**
A hard exit left mounts behind:

```sh
sudo umount -R /mnt/lfs/run /mnt/lfs/sys /mnt/lfs/proc /mnt/lfs/dev
```

**`pkg-config` finds host libraries**
You are outside the chroot. `blfs.sh` builds through `chroot`; use the driver,
not a hand-run `make`.

**The build stops with no error at all**
Out of disk. `df -h /mnt/lfs`. `linux-firmware` and the ISO copy are the two
places where 5 GB disappears without a message.

**A package builds, installs, and is not there**
It installed into the wrong prefix. Check `pkgdir` in the log: a `make install`
without `DESTDIR` writes into the build host, not the package.

## Resume, do not restart

```sh
sudo ./blfs.sh x11          # skips ok steps, retries the failed one
sudo FORCE=1 ./blfs.sh x11  # rebuilds everything in the group
```

A step is `ok` only when the build and the install both finished. `running`
means the process died mid-step; it will run again.

## Inspect the target

```sh
sudo chroot /mnt/lfs pacman -Q | wc -l
sudo chroot /mnt/lfs pacman -Qo /usr/bin/thunar
sudo chroot /mnt/lfs pacman -Qkk glib        # verify files belong and match
sudo chroot /mnt/lfs ldd /usr/bin/xfce4-panel
```

`ldd` showing `not found` means a library dependency is missing at run time,
not at build time: the recipe needs another `depends` entry.

## Start over without losing the base

```sh
rm -rf work/ports state logs cache   # generated data only
./blfs.sh ports
```

Never delete `/mnt/lfs`. If the base itself is broken, rebuild it with
`../lfs-scripts/bootstrap.sh` from the stage that failed, not from scratch.

## What this book cannot help with

Four things were never run on the machine that wrote it: no package was
compiled, no ISO was booted, no install was completed, and no 32-bit program was
run. When one of those fails, the cause is in the recipe or in the target, and
the log is the only evidence you have. Read it before you change anything.
