#!/bin/sh
# Generated from the LFS book: chapter05/linux-headers.xml
set -e

make mrproper
make headers
find usr/include -type f ! -name '*.h' -delete
