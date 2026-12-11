#!/bin/sh
# Generated from the LFS book: chapter07/pip.xml
set -e

# The book runs `python3 -m build` and `python3 -m installer`, but this tree
# has no source for either module, so the step stopped with "No module named
# build".  pip's sdist uses the setuptools backend, the same as the setuptools
# step, so build and install it the same way.
PYTHONPATH=$PWD pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps $PWD
pip3 install --no-index --find-links dist pip
