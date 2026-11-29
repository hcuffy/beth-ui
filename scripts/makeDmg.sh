#!/bin/sh
set -eu

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repositoryRoot"

version=$(tr -d '[:space:]' < VERSION)
appBundle="$repositoryRoot/build/Beth.app"
stagingDirectory="$repositoryRoot/build/dmg-staging"
outputFile="$repositoryRoot/dist/Beth-$version.dmg"

if [ "${SKIP_BUILD:-0}" != "1" ]; then
  UNIVERSAL=1 sh "$repositoryRoot/scripts/buildApp.sh"
fi

if [ ! -d "$appBundle" ]; then
  echo "Missing $appBundle. Run make universal first." >&2
  exit 1
fi

architectures=$(lipo -archs "$appBundle/Contents/MacOS/Beth")
case " $architectures " in
  *" arm64 "*) ;;
  *) echo "build/Beth.app is not universal ($architectures). Run make universal first." >&2; exit 1 ;;
esac
case " $architectures " in
  *" x86_64 "*) ;;
  *) echo "build/Beth.app is not universal ($architectures). Run make universal first." >&2; exit 1 ;;
esac

rm -rf "$stagingDirectory"
mkdir -p "$stagingDirectory" "$repositoryRoot/dist"
ditto "$appBundle" "$stagingDirectory/Beth.app"
ln -s /Applications "$stagingDirectory/Applications"

rm -f "$outputFile"
hdiutil create -volname "Beth" -srcfolder "$stagingDirectory" -ov -format UDZO "$outputFile" > /dev/null
rm -rf "$stagingDirectory"

shasum -a 256 "$outputFile"
echo "Created $outputFile"
