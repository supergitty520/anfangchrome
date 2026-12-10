#!/bin/sh
set -eu
cd "$(dirname "$0")"
xcrun clang++ -std=c++17 -O3 -fobjc-arc -fblocks -mmacosx-version-min=12.0 -arch arm64 -arch x86_64 src/FilmRender.mm -framework Foundation -framework CoreImage -framework CoreGraphics -framework ImageIO -framework Accelerate -lz -o AnfangChrome.lrplugin/film-render
codesign --force --sign - AnfangChrome.lrplugin/film-render
sh build-studio.sh
