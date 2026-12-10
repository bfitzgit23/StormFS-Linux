# Chapter 2: Preparing the Host and the Target

## The host

The host is the machine that runs the build. It needs a C compiler, the
autotools, `pkgconf`, `cmake`, `meson`, `ninja`, `python3`, `curl`, `tar` with
xz and zstd, and, for the ISO, `xorriso`, `squashfs-tools`, `mtools`,
`dosfstools` and `grub`.

`blfs.sh host` finds the host package manager, maps each missing tool to that
manager's package name, and prints the exact install command:

```sh
$ ./blfs.sh host
host      : Linux 6.12.0 x86_64
manager   : apt
missing   : cmake meson ninja xorriso squashfs-tools mtools dosfstools grub
root      : no

-> install command: apt-get install -y cmake meson ninja xorriso squashfs-tools mtools dosfstools grub-pc-bin
```

Nothing is installed until you ask for it:

```sh
$ sudo ./blfs.sh host --install
```

The script knows apt, dnf, yum, pacman, zypper, apk, xbps, emerge, slapt-get,
eopkg, swupd, nix and brew. On a manager it does not know, it still prints the
tool list; install those by hand and the build works.

## The target

The target is the LFS system at `/mnt/lfs`, built by `../lfs-scripts`. Set
another path with `LFS`:

```sh
export LFS=/mnt/lfs
```

`blfs.sh` never guesses it. Every group mounts `/dev`, `/proc`, `/sys` and
`/run` under the target, runs `chroot`, and unmounts them after. That is why the
build groups need root, and why a build that dies hard can leave mounts behind:

```sh
sudo umount -R /mnt/lfs/run /mnt/lfs/sys /mnt/lfs/proc /mnt/lfs/dev
```

## Check the base

Three things must be true before the first group runs:

```sh
# 1. the base exists
ls /mnt/lfs/usr/bin/sh /mnt/lfs/usr/bin/pacman

# 2. the local repository is configured
grep -A2 '\[lfs\]' /mnt/lfs/etc/pacman.conf

# 3. the build helper is there
ls /mnt/lfs/usr/bin/mkpkg
```

If `mkpkg` is missing, `blfs.sh` installs it from
`../lfs-scripts/files/mkpkg` on the first package build. If `pacman` is missing,
the base is not built: run `./blfs.sh base 2`.

## Multilib: decide now

A 64-bit-only base cannot build 32-bit libraries. If you want the multilib
group ([Chapter 6](06-multilib.md)), the base `gcc` must have multilib support,
and that is a decision at base-build time:

```sh
LFS_MULTILIB=1 sudo -E ../lfs-scripts/bootstrap.sh 2
```

Check it before you build anything else:

```sh
printf 'int main(void){return 0;}\n' > /tmp/t.c
gcc -m32 /tmp/t.c -o /tmp/t && /tmp/t && echo "32-bit ok"
```

If that fails, rebuild the base `gcc` with
`--enable-multilib --with-multilib-list=m32,m64` and rerun the base stage.
Rebuilding gcc later is possible, but it requires the whole base stage again, so
decide first.

## Time and disk

Rough numbers for a modern 8-core machine:

| Group | Time | Disk |
|---|---|---|
| `x11` | 1-2 h | 1.5 GB |
| `multilib` | 20-40 min | 400 MB |
| `desktop` | 1-2 h | 1.2 GB |
| `extras` | 30-60 min | 4 GB (browsers and office) |
| `slfs` | 2-4 h | 2 GB |
| `installer` | 20 min | 300 MB |
| ISO | 10-20 min | 3 GB |

`linux-firmware` alone installs about 1.5 GiB. Keep 60 GB free.

## Set up the state directory

The tree keeps its own state, so a failed build resumes:

```text
blfs-scripts/
├── state/build.state    one line per step: ok, fail, running
├── logs/pkg/<name>.log  the full output of one build
├── work/ports/<name>/   generated PKGBUILDs
└── cache/               downloads kept between runs
```

All four are generated and safe to delete. `./blfs.sh clean` removes them after
asking. `./blfs.sh status` prints the state table at any time.

## First run

```sh
cd blfs-scripts
./blfs.sh host --install
./blfs.sh ports
sudo ./blfs.sh base 2
sudo ./blfs.sh base kernel
sudo ./blfs.sh kernel
sudo ./blfs.sh initramfs
./blfs.sh check
sudo ./blfs.sh x11
```

`./blfs.sh ports` writes the PKGBUILDs and checks the group order; it needs no
root and changes nothing outside `blfs-scripts/work`. Run it every time you edit
a manifest. The rest of the book starts at the `x11` group.
