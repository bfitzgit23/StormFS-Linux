#!/bin/sh
# Generated from the LFS book: chapter07/pip.xml
set -e

python3 -m build --wheel --no-isolation
python3 -m installer dist/*.whl
