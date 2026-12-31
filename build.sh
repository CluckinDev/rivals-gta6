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
(cd dist/pengvin && zip -qrX ../rivals-0.29.11-pengvin.zip rivals)
mkdir -p dist/vise/scripts/rivals
cp -r rivals/scripts/. dist/vise/scripts/
cp README.md LICENSE rivals/LICENSE-Perpetuity.txt dist/vise/scripts/rivals/
if [ -d licenses ]; then cp -r licenses dist/vise/scripts/rivals/; fi
(cd dist/vise && zip -qrX ../rivals-0.29.11-vise-scripts.zip scripts)
rm -rf dist/pengvin dist/vise
