#!/usr/bin/env python3
"""Generate the wget-list for the StormFS dpkg + apt book.

Collects the source URLs of every package this tree builds:

  * the shared tables in blfs-scripts/manifest/{x11,xfce,slfs,lib32}.conf:
    field 3 is the tarball, field 9 holds the "url,sha256" patches;
  * the hand-written recipes in apt-scripts/pkgs/*/build.sh: the url= and
    patches= lines.

Usage:
    gen-wget-list.py [--output wget-list] [--tree DIR]

Consume it with:

    wget -i wget-list -P sources
"""

import argparse
import re
import sys
from pathlib import Path

TABLES = ("x11.conf", "xfce.conf", "slfs.conf", "lib32.conf")

URL_RE = re.compile(r"^url=\"?([^\"\s]+)\"?", re.MULTILINE)
PATCHES_RE = re.compile(r"^patches=\"?([^\"]*)\"?", re.MULTILINE)


def table_urls(path: Path):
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


def build_sh_urls(path: Path):
    text = path.read_text(encoding="utf-8", errors="replace")
    urls = []
    m = URL_RE.search(text)
    if m and "://" in m.group(1):
        urls.append((path.parent.name, m.group(1)))
    m = PATCHES_RE.search(text)
    if m:
        for pair in m.group(1).split():
            purl = pair.rsplit(",", 1)[0]
            if "://" in purl:
                urls.append((path.parent.name + ":patch", purl))
    return urls


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--output", default="wget-list", help="output file (default: wget-list)")
    ap.add_argument("--tree", default="", help="path to apt-scripts (default: <repo>/apt-scripts)")
    args = ap.parse_args()

    book_dir = Path(__file__).resolve().parent
    repo = book_dir.parents[1]
    tree = Path(args.tree) if args.tree else repo / "apt-scripts"
    manifest = tree.parent / "blfs-scripts" / "manifest"

    entries = []
    missing = []
    for name in TABLES:
        path = manifest / name
        if not path.is_file():
            missing.append(name)
            continue
        entries.extend(table_urls(path))

    for path in sorted((tree / "pkgs").glob("*/build.sh")):
        entries.extend(build_sh_urls(path))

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
    if missing:
        print(f"warning: tables not found in {manifest}: {', '.join(missing)}", file=sys.stderr)


if __name__ == "__main__":
    main()
