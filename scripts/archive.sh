#!/usr/bin/env bash
# Builds a Mac App Store archive.
#
#   scripts/archive.sh --local          # ad-hoc signed archive in build/local-archive: checks that Release archives
#                                       # cleanly (no Apple account needed). Never touches release archives or build/export.
#   scripts/archive.sh                  # team-signed archive + App Store export (.pkg in build/export) via automatic signing.
#   scripts/archive.sh --upload         # team-signed archive, uploaded straight to App Store Connect.
#   scripts/archive.sh --upload-existing
#                                       # uploads the archive already made for the version and build in project.yml
#                                       # (when an upload failed after archiving).
#
# Everything but --local talks to Apple: it needs your Apple ID signed in to Xcode (Settings › Apple Accounts), may
# create certificates/profiles, and needs TEAM_ID (from the environment or ~/.config/floatdraft/release.env).
#
# Release archives keep the dSYMs needed to read crash reports, so they live in Xcode's Archives folder (shown in the
# Organizer), one per version and build, and are never overwritten. See docs/RELEASING.md.
# Upload an exported .pkg with Transporter or Xcode's Organizer. scripts/release.sh runs the whole release.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/release-env.sh
load_release_env

MODE="${1:-}"
case "$MODE" in
    ""|--local|--upload|--upload-existing) ;;
    *) echo "usage: scripts/archive.sh [--local | --upload | --upload-existing]"; exit 1 ;;
esac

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

if [[ "$MODE" == "--local" ]]; then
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

read_project_version

ARCHIVES_ROOT="$HOME/Library/Developer/Xcode/Archives"
ARCHIVE_NAME="FloatDraft $VERSION ($BUILD).xcarchive"
EXISTING=""
for existing in "$ARCHIVES_ROOT"/*/"$ARCHIVE_NAME"; do
    [[ -e "$existing" ]] && EXISTING="$existing"
done

: "${TEAM_ID:?Set TEAM_ID (in ~/.config/floatdraft/release.env or the environment) to your Apple Developer Team ID, or pass --local}"
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo "TEAM_ID must be a 10-character uppercase alphanumeric Apple Developer Team ID"; exit 1; }

if [[ "$MODE" == "--upload-existing" ]]; then
    [[ -n "$EXISTING" ]] || { echo "no archive named \"$ARCHIVE_NAME\" in $ARCHIVES_ROOT"; exit 1; }
    ARCHIVE="$EXISTING"
    verify_archive "$ARCHIVE"
else
    if [[ -n "$EXISTING" ]]; then
        echo "already archived: $EXISTING"
        echo "If its upload failed, run scripts/archive.sh --upload-existing. Otherwise raise the build number with"
        echo "scripts/bump-version.sh --build (if that build was never uploaded, you can move the archive to the Trash instead)."
        exit 1
    fi
    SIGNING=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_IDENTITY="Apple Development")
    ARCHIVE="$ARCHIVES_ROOT/$(date +%F)/$ARCHIVE_NAME"
    xcodegen generate --quiet
    xcodebuild -project FloatDraft.xcodeproj -scheme FloatDraft -configuration Release \
        -archivePath "$ARCHIVE" -allowProvisioningUpdates "${SIGNING[@]}" archive >build/logs/archive.log 2>&1 \
        || { grep -E 'error:' build/logs/archive.log | sort -u; echo "archive failed (see build/logs/archive.log)"; exit 1; }
    verify_archive "$ARCHIVE"
    echo "Archive: $ARCHIVE"
fi

DESTINATION="export"
[[ "$MODE" == --upload* ]] && DESTINATION="upload"
EXPORT="build/export"
rm -rf "$EXPORT"

OPTIONS="build/ExportOptions.plist"
cat >"$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>${DESTINATION}</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>uploadSymbols</key>
	<true/>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
PLIST

[[ "$DESTINATION" == "upload" ]] && echo "Uploading $VERSION ($BUILD) to App Store Connect…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$OPTIONS" \
    -allowProvisioningUpdates >build/logs/export.log 2>&1 \
    || { grep -E 'error' build/logs/export.log | sort -u; echo "$DESTINATION failed (see build/logs/export.log)"; exit 1; }
if [[ "$DESTINATION" == "upload" ]]; then
    echo "Uploaded $VERSION ($BUILD). App Store Connect processes it for a few minutes and emails you when it is ready."
else
    ls "$EXPORT"
    echo "Upload $EXPORT/*.pkg with Transporter or Xcode Organizer."
fi
