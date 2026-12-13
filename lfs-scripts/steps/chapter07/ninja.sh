#!/bin/sh
# Generated from the LFS book: chapter07/ninja.xml
set -e

# Ninja 1.13.2 dropped the NINJAJOBS support that the book's sed adds, and the
# sed is not idempotent: a second run adds the block again and the build stops
# with "redeclaration of 'int j'".  An earlier run left three copies in this
# tree, so restore the file from the archive when it has more than one copy,
# then add the block only when it is missing.
if [ "$(grep -c NINJAJOBS src/ninja.cc)" -gt 1 ]; then
  arch=$(ls ../ninja-*.tar.* 2>/dev/null | head -n 1)
  [ -n "$arch" ] || { echo "ninja: no source archive to restore src/ninja.cc"; exit 1; }
  tar -xf "$arch" --strip-components=1 "$(basename "${arch%%.tar*}")/src/ninja.cc"
  echo "ninja: restored src/ninja.cc from $arch"
fi

if ! grep -q NINJAJOBS src/ninja.cc; then
  sed -i '/^int GuessParallelism() {/a \
  int   j = 0;\
  char* jobs = getenv( "NINJAJOBS" );\
  if ( jobs != NULL ) j = atoi( jobs );\
  if ( j > 0 ) return j;\
' src/ninja.cc
fi

python3 configure.py --bootstrap --verbose
install -vm755 ninja /usr/bin/
