#!/bin/sh
# Generated from the LFS book: chapter07/meson.xml
set -e

patch -Np1 -i ../
pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist meson
