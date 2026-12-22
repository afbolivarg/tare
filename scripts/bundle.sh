#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Builds build/Tare.app from the Swift package.
#
# Set VERSION to stamp a release, and SIGN_IDENTITY to sign with a certificate.
# Without one, the app is signed ad hoc, which is enough to run it locally.

set -euo pipefail
cd "$(dirname "$0")/.."

version="${VERSION:-$(plutil -extract CFBundleShortVersionString raw Resources/Tare-Info.plist)}"
identity="${SIGN_IDENTITY:--}"
app="build/Tare.app"
contents="$app/Contents"
agent="$contents/Library/LoginItems/Tare Menu Bar.app"

# Optimizing for size beats optimizing for speed here: the work is mostly in the
# kernel, and code that is not there does not have to be paged in.
flags=(-c release -Xswiftc -Osize -Xlinker -dead_strip)
sdk="$(xcrun --sdk macosx --show-sdk-version)"
swift build "${flags[@]}"
products="$(swift build "${flags[@]}" --show-bin-path)"

rm -rf "$app"
mkdir -p "$contents"/{MacOS,Helpers,Resources} "$agent"/Contents/{MacOS,Resources}
cp "$products/TareApp" "$contents/MacOS/Tare"
cp "$products/tare" "$contents/Helpers/tare"
cp "$products/TareAgent" "$agent/Contents/MacOS/Tare Menu Bar"
cp Resources/Tare-Info.plist "$contents/Info.plist"
cp Resources/Agent-Info.plist "$agent/Contents/Info.plist"
cp LICENSE "$contents/Resources/LICENSE"

xcrun actool Resources/Tare.icon --compile "$contents/Resources" \
    --platform macosx --minimum-deployment-target 14.0 --app-icon Tare \
    --output-partial-info-plist build/Icon-Info.plist --errors --warnings >/dev/null
cp "$contents/Resources/Tare.icns" "$agent/Contents/Resources/Tare.icns"

for bundle in "$agent" "$app"; do
    plutil -replace CFBundleShortVersionString -string "$version" "$bundle/Contents/Info.plist"
done

sign=(codesign --force --sign "$identity")
if [[ "$identity" != "-" ]]; then sign+=(--options runtime --timestamp); fi
for binary in "$contents/MacOS/Tare" "$contents/Helpers/tare" "$agent/Contents/MacOS/Tare Menu Bar"; do
    strip -x "$binary"
    # SwiftPM records the oldest supported system as the SDK, and macOS would
    # then draw the app the way that system did. This records the real one.
    xcrun vtool -set-build-version macos 14.0 "$sdk" -replace -output "$binary" "$binary"
done
# Inside out: a signature covers everything within its bundle.
"${sign[@]}" "$contents/Helpers/tare"
"${sign[@]}" "$agent"
"${sign[@]}" "$app"

echo "Built $app $version ($(du -sh "$app" | cut -f1 | xargs))"
