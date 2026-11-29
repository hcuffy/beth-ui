#!/bin/sh
set -eu

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
workDirectory=$(mktemp -d)
trap 'rm -rf "$workDirectory"' EXIT

swift "$repositoryRoot/scripts/makeIcon.swift" "$workDirectory/AppIcon.iconset"
iconutil --convert icns --output "$repositoryRoot/Resources/AppIcon.icns" "$workDirectory/AppIcon.iconset"
sips --setProperty format png --resampleWidth 512 "$repositoryRoot/Resources/AppIcon.icns" --out "$repositoryRoot/docs/AppIcon.png" > /dev/null
echo "Wrote Resources/AppIcon.icns and docs/AppIcon.png"
