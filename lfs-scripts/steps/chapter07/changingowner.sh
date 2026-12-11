#!/bin/sh
# Generated from the LFS book: chapter07/changingowner.xml
#
# The generated line was `chown --from <userinput remap='user'>lfs ...`, which
# chown cannot read: the markup was copied into the command.  A plain
# recursive chown does the book's step.
set -e

LFS=${LFS:-/mnt/lfs}
chown -R root:root "$LFS"/{usr,lib,var,etc,bin,sbin,tools}
case $(uname -m) in
  x86_64) chown -R root:root "$LFS/lib64" ;;
esac
