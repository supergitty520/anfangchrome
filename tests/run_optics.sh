#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
d=$(mktemp -d)
trap 'unlink "$d/optics" 2>/dev/null || true; rmdir "$d"' EXIT
xcrun clang++ -std=c++17 -O3 -fobjc-arc -fblocks tests/optics_test.mm -framework Foundation -framework CoreImage -framework CoreGraphics -framework ImageIO -framework Accelerate -lz -o "$d/optics"
"$d/optics"
