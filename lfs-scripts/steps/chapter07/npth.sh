#!/bin/sh
# Generated from the LFS book: chapter07/npth.xml
set -e

./configure --prefix=/usr
make
make install
