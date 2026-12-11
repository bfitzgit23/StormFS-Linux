#!/bin/sh
# Generated from the LFS book: chapter07/meson.xml
set -e

# No patch file is named for meson in this tree; the empty `patch -Np1 -i ../`
# would stop the step.
pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist meson
