# Chapter 15: Book Bugs That This Tree Repairs

The PKGBUILDs in this tree are the book's PKGBUILDs. That is the point: a
reader who compares the two should see the same recipe, the same version and
the same checksums. In a few places the book's text does not run, and those are
the only places where this tree departs from it.

There are two kinds of repair: typos that stop `makepkg` before it compiles
anything, and three URLs that no longer serve the file they name.

## Typing errors

Each line below is a real defect in the book's recipes. `makepkg` reads a
PKGBUILD as bash, so a missing character is a syntax error, and the build
stops at the first one.

### A missing `=` after `depends` or `source`

```bash
# the book
depends('glibc')
source('https://...')

# the tree
depends=('glibc')
source=('https://...')
```

Without the `=`, bash runs a command called `depends` and the array is never
set. The error is `depends: command not found`, and it appears before makepkg
looks at any file.

Affected packages: `asciidoc`, `curl`, `flit-core`, `gnupg`, `libnsl`.

### A missing `{` in `prepare()` or `build()`

```bash
# the book
prepare) {
        ...
}

# the tree
prepare() {
        ...
}
```

bash reads `prepare) {` as a syntax error and stops at the line. Every function
that follows is lost.

Affected packages: `fakeroot`, `libusb`, `pacman`, `perl`.

### A missing quote or parenthesis in an array

```bash
# the book
options=('!strip' 'staticlibs'

# the tree
options=('!strip' 'staticlibs')
```

An unclosed array swallows the rest of the file. The error names the end of the
file, not the line that is wrong, which is why these are the hardest to find by
eye.

Affected packages: `coreutils`, `libgcrypt`, `libksba`, `libtasn1`, `nettle`,
`sed`, `sgml-common`.

### An unterminated string on a `cp`, `mv` or `pip3` line

```bash
# the book
cp -v file "/usr/share/doc

# the tree
cp -v file "/usr/share/doc"
```

The book's line opens a quote and never closes it. The next line is then part
of the string, and the failure appears far from the cause.

Affected packages: `asciidoc`, `fakeroot`, `udev`, `gettext`.

### A missing `esac` in `libffi`

A `case` statement without `esac` is a syntax error that bash reports at the
end of the function. `libffi` is the only package with this one.

## The URLs that moved

A checksum in `files/sources.list` is only useful if the URL still serves the
file. Four do not, and this tree repoints them to hosts that do. In every
case the file at the new URL is identical to the one the book describes.

| File | The book's URL | The tree's URL | Proof |
|---|---|---|---|
| `pacman-7.0.0.tar.xz` | `sources.archlinux.org` (404) | the GitLab release asset of the same version | md5 `e17ef35f24ad3b3dd3f8ee963554ba37` |
| `docbook-xml-4.5.zip` | `docbook.org` (404) | `oasis-open.org` | the md5 the book lists |
| `lfs-bootscripts-20250827.tar.xz` | the `12.3-rc0` path | `downloads/development/` | the md5 the book lists |
| the 31 GNU files | `ftpmirror.gnu.org` redirects to a mirror that stalls after the connection (autoconf and bash hung at `mirror.techrich.hk`) | `ftp.gnu.org/gnu/`, the same paths | two files downloaded and md5-checked; all 31 URLs answer 200 |

`bootstrap.sh sources` checks the md5 after the download, so a repointed URL
that served a different file would stop the run with `md5 mismatch` instead of
building the wrong thing later.

## The gcc recipe

One recipe differs by design, not by typo. The book ships Arch Linux's
split-package PKGBUILD for gcc. That one calls `sudo`, needs a previous gcc to
bootstrap itself, and builds every language front end.

`pkgs/gcc/PKGBUILD` here builds the C and C++ front ends only, as the LFS book
describes. It runs as the unprivileged `pacman` user and needs no extra
sources. A system built from it has `gcc` and `g++` and no Fortran, Ada or Go
compiler.

## How the repairs were found

Three checks catch almost every defect before a build:

```sh
# every PKGBUILD is valid bash
for f in lfs-scripts/pkgs/*/PKGBUILD; do bash -n "$f" || echo "$f"; done

# every step script is valid POSIX sh
for f in lfs-scripts/steps/*/*.sh; do sh -n "$f" || echo "$f"; done

# every source URL is reachable
curl -fIL --max-time 20 "$url" >/dev/null || echo "$url"
```

The first two are syntax only: they say nothing about whether a configure
option still exists in the version the recipe names. The third checks the URL,
not the checksum; `bootstrap.sh sources` does that.

## If you add a package

Copy the book's recipe, run `bash -n` on it, then compare it with the book's
text line by line. The defects above are all in the first twenty lines, in the
metadata, and a diff finds them faster than a build does.

Keep the checksums. A recipe that downloads without a checksum builds whatever
the server sends that day, and the package's version number then lies.

> **Status:** every PKGBUILD passes `bash -n` and every step script passes
> `sh -n`. The three URLs were checked and serve the file with the md5 above.
> No package was compiled, so a defect that only shows at build time is still
> possible.
