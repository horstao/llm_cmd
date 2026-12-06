#!/usr/bin/env bash
# Builds llm-cmd_<version>_all.deb (run on Debian/Ubuntu)
set -euo pipefail

VERSION="${1:-0.1.0}"
PKG="llm-cmd_${VERSION}_all"

rm -rf build
mkdir -p "build/$PKG/DEBIAN" "build/$PKG/usr/bin"
install -m 0755 llm_cmd "build/$PKG/usr/bin/llm_cmd"
install -m 0755 llm_ask "build/$PKG/usr/bin/llm_ask"

cat > "build/$PKG/DEBIAN/control" <<EOF
Package: llm-cmd
Version: $VERSION
Section: utils
Priority: optional
Architecture: all
Depends: bash, curl, jq
Maintainer: Your Name <you@example.com>
Description: Natural language to shell commands via Claude
 Sends your request and basic system context to the Claude API,
 shows the suggested command and runs it after confirmation.
 .
 llm_ask: Ask a natural-language question and print the LLM output without executing anything.
EOF

dpkg-deb --build --root-owner-group "build/$PKG"
echo "Built: build/$PKG.deb"
