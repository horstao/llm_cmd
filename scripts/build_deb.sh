#!/usr/bin/env bash
###############################################################################
#
# Package .deb Builder
#
# Author: Horst Erdmann
#
###############################################################################

#!/bin/sh
set -e

# Go to the repo root, wherever the script is run from
cd "$(dirname "$0")/.."

# Runs tests 
./test/test_bash.sh

# Build Package
dpkg-buildpackage -us -uc -b

# Read name and version from debian/changelog
pkg=$(dpkg-parsechangelog -S Source)
ver=$(dpkg-parsechangelog -S Version)

# Move only this build's files (.deb, .buildinfo, .changes)
rm -rf dist
mkdir -p dist
mv -f ../llm-cmd*.deb dist/
mv -f ../llm-cmd*.buildinfo dist/
mv -f ../llm-cmd*.changes dist/

# Cleanup
debian/rules clean