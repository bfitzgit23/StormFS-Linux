#!/bin/sh
# Generated from the LFS book: chapter07/libcap.xml
set -e

sed -i '/install -m.*STA/d' libcap/Makefile
make prefix=/usr lib=lib
make prefix=/usr lib=lib install
