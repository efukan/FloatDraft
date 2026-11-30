#!/usr/bin/env bash
# Raises the version in project.yml and regenerates the Xcode project.
#
#   scripts/bump-version.sh 1.2.0     # new version, build number + 1, and a release-notes template for 1.2.0 in
#                                     # docs/APP_STORE.md (replacing the previous version's notes; git keeps them)
#   scripts/bump-version.sh --build   # same version, build number + 1 (to upload a fixed binary)
#
# Offline only. scripts/release.sh refuses to run until the TODO lines of the template are replaced.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/release-env.sh

usage() { echo "usage: scripts/bump-version.sh <new version, e.g. 1.2.0> | --build"; exit 1; }
[[ $# -eq 1 ]] || usage

read_project_version
OLD_VERSION="$VERSION"
OLD_BUILD="$BUILD"
[[ "$OLD_BUILD" =~ ^[0-9]+$ ]] || { echo "CURRENT_PROJECT_VERSION ($OLD_BUILD) is not a whole number"; exit 1; }
NEW_BUILD=$((OLD_BUILD + 1))

if [[ "$1" == "--build" ]]; then
    NEW_VERSION="$OLD_VERSION"
else
    NEW_VERSION="$1"
    [[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
    # Each part compared as a number: 1.10.0 > 1.9.0.
    IFS=. read -r a1 a2 a3 <<<"$OLD_VERSION"
    IFS=. read -r b1 b2 b3 <<<"$NEW_VERSION"
    if ! (( b1 > a1 || (b1 == a1 && (b2 > a2 || (b2 == a2 && b3 > ${a3:-0}))) )); then
        echo "the new version ($NEW_VERSION) must be higher than the current one ($OLD_VERSION)"
        exit 1
    fi
fi

for key in MARKETING_VERSION CURRENT_PROJECT_VERSION; do
    [[ "$(grep -c "^[[:space:]]*$key:" project.yml)" == 1 ]] || { echo "expected exactly one $key in project.yml"; exit 1; }
done
sed -i '' -E \
    -e "s/^([[:space:]]*MARKETING_VERSION:).*/\1 $NEW_VERSION/" \
    -e "s/^([[:space:]]*CURRENT_PROJECT_VERSION:).*/\1 $NEW_BUILD/" \
    project.yml
xcodegen generate --quiet
echo "project.yml: $OLD_VERSION ($OLD_BUILD) → $NEW_VERSION ($NEW_BUILD)"

if [[ "$NEW_VERSION" != "$OLD_VERSION" ]]; then
    # Replace everything between the release-notes heading and the next "---" with a template for the new version.
    DOC="docs/APP_STORE.md"
    grep -q '^### リリースノート' "$DOC" || { echo "$DOC: no \"### リリースノート\" heading"; exit 1; }
    TMP="$(mktemp)"
    trap 'rm -f "$TMP"' EXIT
    awk -v version="$NEW_VERSION" '
        /^### リリースノート/ {
            print
            print version ":"
            print "```"
            print "TODO: 日本語のリリースノート（「・」で始まる箇条書き）"
            print "```"
            print "```"
            print "TODO: English release notes (bullets starting with \"• \")"
            print "```"
            print ""
            skipping = 1
            next
        }
        skipping && /^---$/ { skipping = 0 }
        !skipping { print }
    ' "$DOC" >"$TMP"
    cat "$TMP" >"$DOC"
    echo "$DOC: added a release-notes template for $NEW_VERSION"
    echo
    echo "Next: write the release notes in $DOC (and the description and review notes if features changed),"
    echo "then check them with: swift scripts/asc.swift check"
fi
