#!/bin/sh
# Generated from the LFS book: chapter07/gettext.xml
set -e

./configure --disable-shared
make
cp -v gettext-tools/src/{msgfmt,msgmerge,xgettext} /usr/bin
