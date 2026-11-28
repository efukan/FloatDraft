#!/usr/bin/env bash
# Builds a Mac App Store archive.
#
#   scripts/archive.sh --local          # ad-hoc signed archive in build/local-archive: checks that Release archives
#                                       # cleanly (no Apple account needed). Never touches release archives or build/export.
#   TEAM_ID=XXXXXXXXXX scripts/archive.sh
#                                       # team-signed archive + App Store export (.pkg) via automatic signing.
#                                       # Needs your Apple ID signed in to Xcode; may create certificates/profiles.
#
# Release archives keep the dSYMs needed to read crash reports, so they live in Xcode's Archives folder (shown in the
# Organizer), one per version and build, and are never overwritten. See docs/RELEASING.md.
# Upload the exported .pkg with Transporter or Xcode's Organizer.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build/logs

CLEANUP_PATHS=()
cleanup() {
    if [[ ${#CLEANUP_PATHS[@]} -gt 0 ]]; then
        rm -rf "${CLEANUP_PATHS[@]}"
    fi
}
trap cleanup EXIT

verify_archive() {
    local app="$1/Products/Applications/FloatDraft.app"
    local bin="$app/Contents/MacOS/FloatDraft"
    local archs
    archs="$(lipo -archs "$bin")"
    [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || { echo "archive is not universal: $archs"; exit 1; }
    local signed_bundles
    signed_bundles="$(find "$app/Contents/Resources" -name '*.bundle' -maxdepth 1 -exec test -d '{}/Contents/_CodeSignature' \; -print)"
    [[ -z "$signed_bundles" ]] || { echo "signed resource bundle found in archive: $signed_bundles"; exit 1; }
    local ent
    ent="$(mktemp)"
    CLEANUP_PATHS+=("$ent")
    codesign -d --entitlements - --xml "$bin" 2>/dev/null >"$ent"
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$ent")" == "true" ]] \
        || { echo "app sandbox entitlement missing or false in archive"; exit 1; }
    local extra
    extra="$(plutil -convert json -o - "$ent" | /usr/bin/python3 -I -c 'import json,sys; print("\n".join(sorted(json.load(sys.stdin))))' | grep -v '^com.apple.security.app-sandbox$' || true)"
    [[ -z "$extra" ]] || { echo "unexpected entitlements in archive:"; echo "$extra"; exit 1; }
}

if [[ "${1:-}" == "--local" ]]; then
    ARCHIVE="build/local-archive/FloatDraft.xcarchive"
    xcodegen generate --quiet
    rm -rf "$ARCHIVE"
    xcodebuild -project FloatDraft.xcodeproj -scheme FloatDraft -configuration Release \
        -archivePath "$ARCHIVE" archive >build/logs/archive.log 2>&1 \
        || { grep -E 'error:' build/logs/archive.log | sort -u; echo "archive failed (see build/logs/archive.log)"; exit 1; }
    verify_archive "$ARCHIVE"
    echo "Local archive: $ARCHIVE"
    exit 0
fi

VERSION="$(awk '/MARKETING_VERSION:/ { print $2; exit }' project.yml)"
BUILD="$(awk '/CURRENT_PROJECT_VERSION:/ { print $2; exit }' project.yml)"
[[ -n "$VERSION" && -n "$BUILD" ]] || { echo "could not read the version and build number from project.yml"; exit 1; }

ARCHIVES_ROOT="$HOME/Library/Developer/Xcode/Archives"
ARCHIVE_NAME="FloatDraft $VERSION ($BUILD).xcarchive"
for existing in "$ARCHIVES_ROOT"/*/"$ARCHIVE_NAME"; do
    if [[ -e "$existing" ]]; then
        echo "already archived: $existing"
        echo "Raise CURRENT_PROJECT_VERSION in project.yml. If that build was never uploaded, you can move the archive to the Trash instead."
        exit 1
    fi
done

: "${TEAM_ID:?Set TEAM_ID to your Apple Developer Team ID, or pass --local}"
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo "TEAM_ID must be a 10-character uppercase alphanumeric Apple Developer Team ID"; exit 1; }
SIGNING=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_IDENTITY="Apple Development")

ARCHIVE="$ARCHIVES_ROOT/$(date +%F)/$ARCHIVE_NAME"
EXPORT="build/export"
xcodegen generate --quiet
rm -rf "$EXPORT"

xcodebuild -project FloatDraft.xcodeproj -scheme FloatDraft -configuration Release \
    -archivePath "$ARCHIVE" -allowProvisioningUpdates "${SIGNING[@]}" archive >build/logs/archive.log 2>&1 \
    || { grep -E 'error:' build/logs/archive.log | sort -u; echo "archive failed (see build/logs/archive.log)"; exit 1; }
verify_archive "$ARCHIVE"

OPTIONS="build/ExportOptions.plist"
cat >"$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>export</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$OPTIONS" \
    -allowProvisioningUpdates >build/logs/export.log 2>&1 \
    || { grep -E 'error' build/logs/export.log | sort -u; echo "export failed (see build/logs/export.log)"; exit 1; }
ls "$EXPORT"
echo "Archive: $ARCHIVE"
echo "Upload $EXPORT/*.pkg with Transporter or Xcode Organizer."
