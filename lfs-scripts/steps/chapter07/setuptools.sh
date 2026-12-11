#!/bin/sh
# Generated from the LFS book: chapter07/setuptools.xml
set -e

# The build backend is setuptools.build_meta, so setuptools must be importable
# while no isolation runs.  PYTHONPATH=$PWD gives pip the copy in the sdist.
PYTHONPATH=$PWD pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist setuptools
