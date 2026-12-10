#!/usr/bin/env python3
"""Generate the wget-list for the StormFS BLFS (with pacman) book.

Reads the package tables that drive the build and writes one URL per line:

  * blfs-scripts/manifest/{x11,xfce,slfs,lib32}.conf -> field 3 of each row,
    plus the patches in field 9 ("url,sha256" pairs);
  * blfs-scripts/pkgs/*/PKGBUILD -> the URLs in source=(...), with $pkgver and
    ${pkgver} replaced by the pkgver line.

Usage:
    gen-wget-list.py [--output wget-list] [--tree DIR]

Consume it with:

    wget -i wget-list -P sources
    aria2c -i wget-list -d sources
"""

import argparse
import re
import sys
from pathlib import Path

TABLES = ("x11.conf", "xfce.conf", "slfs.conf", "lib32.conf")

SOURCE_RE = re.compile(r"^source\s*=\s*\((.*?)\)", re.MULTILINE | re.DOTALL)
PKGVER_RE = re.compile(r"^pkgver=(\S+)", re.MULTILINE)


def table_urls(path: Path):
    """URLs from one manifest table: the tarball and every patch."""
    urls = []
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split("|")
        if len(fields) < 4:
            continue
        name, url = fields[0], fields[2]
        if "://" in url:
            urls.append((name, url))
        if len(fields) >= 9:
            for pair in fields[8].split():
                purl = pair.rsplit(",", 1)[0]
                if "://" in purl:
                    urls.append((name + ":patch", purl))
    return urls


def pkgbuild_urls(path: Path):
    """URLs from a hand-written PKGBUILD, with $pkgver expanded."""
    text = path.read_text(encoding="utf-8", errors="replace")
    m = PKGVER_RE.search(text)
    ver = m.group(1) if m else ""
    src = SOURCE_RE.search(text)
    if not src:
        return []
    urls = []
    for token in src.group(1).split():
        # "alias::real-url" keeps the real URL
        url = token.split("::", 1)[-1].strip("'\"")
        url = url.replace("${pkgver}", ver).replace("$pkgver", ver)
        if "://" in url:
            urls.append((path.parent.name, url))
    return urls


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--output", default="wget-list", help="output file (default: wget-list)")
    ap.add_argument("--tree", default="", help="path to blfs-scripts (default: <repo>/blfs-scripts)")
    args = ap.parse_args()

    book_dir = Path(__file__).resolve().parent
    repo = book_dir.parents[1]
    tree = Path(args.tree) if args.tree else repo / "blfs-scripts"

    entries = []
    missing_tables = []
    for name in TABLES:
        path = tree / "manifest" / name
        if not path.is_file():
            missing_tables.append(name)
            continue
        entries.extend(table_urls(path))

    for path in sorted((tree / "pkgs").glob("*/PKGBUILD")):
        entries.extend(pkgbuild_urls(path))

    seen = set()
    lines = []
    for _name, url in entries:
        if url in seen:
            continue
        seen.add(url)
        lines.append(url)

    out = Path(args.output)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    print(f"wrote {len(lines)} URLs to {out}")
    if missing_tables:
        print(f"warning: tables not found in {tree}/manifest: {', '.join(missing_tables)}", file=sys.stderr)


if __name__ == "__main__":
    main()
