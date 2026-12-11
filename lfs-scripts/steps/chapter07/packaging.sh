#!/bin/sh
# Generated from the LFS book: chapter07/packaging.xml
#
# wheel needs packaging>=24.0, and every install here runs with --no-index from
# a local directory, so the dependency must be installed before wheel.  The
# build backend is flit_core, which the flit-core step installs.
set -e

pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist packaging
