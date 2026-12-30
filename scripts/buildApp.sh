#!/bin/sh
set -eu

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repositoryRoot"

configuration="${CONFIGURATION:-release}"
signingIdentity="${SIGNING_IDENTITY:-}"
if [ -z "$signingIdentity" ]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -qF '"Beth Dev"'; then
    signingIdentity="Beth Dev"
  else
    signingIdentity="-"
  fi
fi
version=$(tr -d '[:space:]' < VERSION)
buildNumber=$(git rev-list --count HEAD 2>/dev/null || echo 0)
releaseLabel="${RELEASE_LABEL:-$version}"
case "$releaseLabel" in
  '' | *[!0-9A-Za-z.-]*)
    echo "RELEASE_LABEL may contain only letters, digits, dots and dashes." >&2
    exit 1
    ;;
esac
updatePublicKey="${UPDATE_PUBLIC_KEY:-}"
if [ -z "$updatePublicKey" ] && [ -f Resources/UpdatePublicKey.txt ]; then
  updatePublicKey=$(tr -d '[:space:]' < Resources/UpdatePublicKey.txt)
fi

if [ "${UNIVERSAL:-0}" = "1" ]; then
  set -- --build-system swiftbuild --arch arm64 --arch x86_64
else
  set --
fi
if [ "${SKIP_COMPILE:-0}" != "1" ]; then
  swift build -c "$configuration" "$@"
fi
binaryDirectory=$(swift build -c "$configuration" "$@" --show-bin-path)
if [ ! -x "$binaryDirectory/Beth" ] || [ ! -x "$binaryDirectory/BethCLI" ]; then
  echo "Missing built binaries in $binaryDirectory. Run without SKIP_COMPILE first." >&2
  exit 1
fi

appBundle="$repositoryRoot/build/Beth.app"
rm -rf "$appBundle"
mkdir -p "$appBundle/Contents/MacOS" "$appBundle/Contents/Resources" "$appBundle/Contents/Helpers"

cp "$binaryDirectory/Beth" "$appBundle/Contents/MacOS/Beth"
cp "$binaryDirectory/BethCLI" "$appBundle/Contents/Helpers/beth"
cp docs/MANUAL.md "$appBundle/Contents/Resources/MANUAL.md"
sed -e "s/__VERSION__/$version/" -e "s/__BUILD__/$buildNumber/" -e "s/__RELEASE_LABEL__/$releaseLabel/" -e "s|__UPDATE_PUBLIC_KEY__|$updatePublicKey|" Resources/Info.plist > "$appBundle/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$appBundle/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$appBundle/Contents/Info.plist"
fi

helper="$appBundle/Contents/Helpers/beth"
if [ "$signingIdentity" = "-" ]; then
  codesign --force --options runtime --identifier beth --sign - "$helper"
  codesign --force --options runtime --entitlements Resources/Beth.entitlements --sign - "$appBundle"
elif [ "$signingIdentity" = "Beth Dev" ]; then
  codesign --force --options runtime --identifier beth --sign "$signingIdentity" "$helper"
  codesign --force --options runtime --entitlements Resources/Beth.entitlements --sign "$signingIdentity" "$appBundle"
else
  codesign --force --timestamp --options runtime --identifier beth --sign "$signingIdentity" "$helper"
  codesign --force --timestamp --options runtime --entitlements Resources/Beth.entitlements --sign "$signingIdentity" "$appBundle"
fi
codesign --verify --strict "$appBundle"

echo "Built $appBundle ($version, build $buildNumber)"
