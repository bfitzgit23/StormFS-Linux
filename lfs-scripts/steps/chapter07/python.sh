#!/bin/sh
# Generated from the LFS book: chapter07/python.xml
set -e

./configure --prefix=/usr   \
            --enable-shared \
            --without-ensurepip
make
make install
# --without-ensurepip leaves pip out of the install, but the ensurepip module
# and its bundled pip wheel are there.  The wheel, setuptools, pip and meson
# steps below run pip3, so create it here.
python3 -m ensurepip --upgrade
