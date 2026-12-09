#!/bin/sh
# Generated from the LFS book: chapter07/changingowner.xml
set -e

chown --from <userinput remap='user'>lfs</userinput> -R root:root $LFS/{usr,lib,var,etc,bin,sbin,tools}
case $(uname -m) in
  x86_64) chown --from <userinput remap='user'>lfs</userinput> -R root:root $LFS/lib64 ;;
esac
