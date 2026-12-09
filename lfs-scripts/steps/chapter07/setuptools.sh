#!/bin/sh
# Generated from the LFS book: chapter07/setuptools.xml
set -e

pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist setuptools
