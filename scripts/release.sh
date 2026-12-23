#!/bin/sh
set -e
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/Local.xcconfig"
profile="${DOCUMENTS_NOTARY_PROFILE:?}"
output="$root/build/release"
archive="$output/Documents.xcarchive"
app="$output/Documents.app"
zip="$output/Documents.zip"

rm -rf "$output"
cd "$root"
xcodegen generate
xcodebuild archive -project Documents.xcodeproj -scheme Documents -configuration Release -archivePath "$archive" -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$output" -exportOptionsPlist "$root/scripts/ExportOptions.plist" -allowProvisioningUpdates
codesign --verify --deep --strict --verbose=2 "$app"
[ "$(plutil -extract CFBundleDevelopmentRegion raw "$app/Contents/Info.plist")" = en ]
[ -d "$app/Contents/Resources/fr.lproj" ]

ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl -a -vv -t exec "$app"
rm -f "$zip"
echo "$app"
