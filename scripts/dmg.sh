#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Builds build/Tare.dmg, the disk image that a release offers for download.
#
# With SIGN_IDENTITY, a Developer ID certificate, and NOTARY_PROFILE, a profile
# stored by `notarytool store-credentials`, the image is signed and notarized.

set -euo pipefail
cd "$(dirname "$0")/.."

image="build/Tare.dmg"
scripts/bundle.sh

folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
chmod 755 "$folder"
ditto build/Tare.app "$folder/Tare.app"
ln -s /Applications "$folder/Applications"
rm -f "$image"
hdiutil create -quiet -volname Tare -srcfolder "$folder" -fs APFS -format ULFO "$image"

if [[ -n "${SIGN_IDENTITY:-}" ]]; then codesign --sign "$SIGN_IDENTITY" --timestamp "$image"; fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$image" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$image"
fi

echo "Built $image ($(du -h "$image" | cut -f1 | xargs))"
