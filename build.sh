#!/bin/sh
# Compiles the native module and puts the release archives in dist/.
set -eu
cd "$(dirname "$0")"
${CC:-cc} -shared -fPIC -O2 -s -Wall -Wextra -fvisibility=hidden rivals/src/rivals.c -o rivals/librivals.so -lpthread
rm -rf dist
mkdir -p dist/pengvin
cp -r rivals dist/pengvin/
cp README.md LICENSE dist/pengvin/rivals/
if [ -d licenses ]; then cp -r licenses dist/pengvin/rivals/; fi
(cd dist/pengvin && zip -qrX ../rivals-0.29.10-pengvin.zip rivals)
rm -rf dist/pengvin dist/vise
