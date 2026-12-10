#!/bin/sh
# Package the built plug-in and its notices for the v2.5.2 release.
set -eu
cd "$(dirname "$0")"
plugin=AnfangChrome.lrplugin
asset=AnfangChrome-macOS-2.5.2.zip
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
for exe in "$plugin/film-render" "$plugin/AnfangChrome Studio.app/Contents/MacOS/AnfangChromeStudio"; do
  test -x "$exe"
  archs=$(xcrun lipo -archs "$exe")
  for cpu in arm64 x86_64; do
    case " $archs " in
      *" $cpu "*) ;;
      *) echo "Missing $cpu in $exe" >&2; exit 1 ;;
    esac
  done
done
codesign --verify --strict "$plugin/film-render"
codesign --verify --strict "$plugin/AnfangChrome Studio.app"
mkdir -p dist
cp -R "$plugin" "$stage/"
cp LICENSE "$stage/$plugin/LICENSE"
cp NOTICE.md "$stage/$plugin/NOTICE.md"
(cd "$stage" && COPYFILE_DISABLE=1 /usr/bin/zip -q -X -r "$asset" "$plugin" -x '*/.DS_Store')
unzip -tq "$stage/$asset"
mv "$stage/$asset" "dist/$asset"
(cd dist && shasum -a 256 "$asset" > "$asset.sha256")
