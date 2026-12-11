#!/bin/sh
# Generated from the LFS book: chapter07/curl.xml
set -e

./configure --prefix=/usr                           \
            --disable-static                        \
            --with-openssl                          \
            --without-libpsl                        \
            --with-ca-path=/etc/ssl/certs
make
make install
