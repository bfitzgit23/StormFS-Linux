#!/usr/bin/env python3
"""Generate the wget-list for the StormFS LFS (with pacman) book.

Two sources:

  * lfs-scripts/files/sources.list - three columns: md5, file name, URL.  An md5
    of "-" means the book lists no checksum for that file.
  * the kernel tarball, which the driver downloads itself instead of taking it
    from sources.list.  KERNEL selects the version (default 7.3.8); a release
    candidate comes from vX.x/testing/.

Usage:
    gen-wget-list.py [--output wget-list] [--tree DIR] [--kernel VER]

Consume it with:

    wget -i wget-list -P sources
"""

import argparse
import sys
from pathlib import Path

DEFAULT_KERNEL = "7.3.8"


def sources_list_urls(path: Path, kernel: str):
    """URLs from sources.list, plus the kernel tarball."""
    urls = []
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split()
        if len(fields) < 3:
            continue
        url = fields[-1]
        if "://" in url:
            urls.append((fields[-2], url))

    major = kernel.split(".")[0]
    if "-rc" in kernel:
        kurl = f"https://www.kernel.org/pub/linux/kernel/v{major}.x/testing/linux-{kernel}.tar.xz"
    else:
        kurl = f"https://www.kernel.org/pub/linux/kernel/v{major}.x/linux-{kernel}.tar.xz"
    urls.append((f"linux-{kernel}", kurl))
    return urls


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--output", default="wget-list", help="output file (default: wget-list)")
    ap.add_argument("--tree", default="", help="path to lfs-scripts (default: <repo>/lfs-scripts)")
    ap.add_argument("--kernel", default=DEFAULT_KERNEL, help=f"kernel version (default {DEFAULT_KERNEL})")
    args = ap.parse_args()

    kernel = args.kernel
    # kernel.org never names the first release of a series "X.Y.0".
    if kernel.count(".") == 2 and kernel.endswith(".0"):
        kernel = kernel[:-2]

    book_dir = Path(__file__).resolve().parent
    repo = book_dir.parents[1]
    tree = Path(args.tree) if args.tree else repo / "lfs-scripts"
    src_list = tree / "files" / "sources.list"

    if not src_list.is_file():
        print(f"error: {src_list} not found", file=sys.stderr)
        raise SystemExit(1)

    seen = set()
    lines = []
    for _name, url in sources_list_urls(src_list, kernel):
        if url in seen:
            continue
        seen.add(url)
        lines.append(url)

    out = Path(args.output)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {len(lines)} URLs to {out}")


if __name__ == "__main__":
    main()
