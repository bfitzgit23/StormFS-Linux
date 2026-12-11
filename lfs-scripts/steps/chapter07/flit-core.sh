#!/bin/sh
# Generated from the LFS book: chapter07/flit-core.xml
#
# The wheel step builds with flit_core, and it builds without isolation, so
# flit_core must be installed first.  Its own build backend is flit_core, so
# PYTHONPATH=$PWD lets pip import the copy in the source tree.
set -e

PYTHONPATH=$PWD pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist flit_core
