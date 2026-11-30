#!/usr/bin/env bash
# Releases the version in project.yml to the Mac App Store, as far as it can be automated.
#
#   scripts/release.sh                 # checks → verify.sh → archive → upload → git tag → App Store Connect setup
#   scripts/release.sh --submit        # the same, then submits for App Review (asks first)
#   scripts/release.sh --after-upload  # only the steps after the upload (when the upload was done or retried by hand)
#
# Talks to Apple. Needs TEAM_ID and your Apple ID signed in to Xcode. With an App Store Connect API key
# (ASC_KEY_ID / ASC_ISSUER_ID in ~/.config/floatdraft/release.env) it also waits for the build to be processed,
# creates the App Store version, fills in the texts from docs/APP_STORE.md and selects the build; without one it
# stops after the upload and prints what is left to do by hand. See docs/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/release-env.sh
load_release_env

SUBMIT=0
AFTER_UPLOAD=0
for arg in "$@"; do
    case "$arg" in
        --submit) SUBMIT=1 ;;
        --after-upload) AFTER_UPLOAD=1 ;;
        *) echo "usage: scripts/release.sh [--submit] [--after-upload]"; exit 1 ;;
    esac
done

step() { printf '\n\033[1m▶ %s\033[0m\n' "$1"; }
pass() { printf '  \033[32m✔ %s\033[0m\n' "$1"; }
fail() { printf '  \033[31m✘ %s\033[0m\n' "$1"; exit 1; }

read_project_version
TAG="v$VERSION-build$BUILD"
ARCHIVES_ROOT="$HOME/Library/Developer/Xcode/Archives"
printf '\033[1mFloatDraft %s (%s)\033[0m\n' "$VERSION" "$BUILD"

if [[ $AFTER_UPLOAD -eq 0 ]]; then
    step "Checks before building"
    command -v xcodegen >/dev/null || fail "xcodegen is not installed (brew install xcodegen)"
    [[ -n "${TEAM_ID:-}" ]] || fail "TEAM_ID is not set. Copy scripts/release.env.example to ~/.config/floatdraft/release.env and fill it in"
    [[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || fail "TEAM_ID must be a 10-character uppercase alphanumeric Team ID"
    pass "TEAM_ID set"

    [[ -z "$(git status --porcelain)" ]] || { git status --short; fail "commit or stash your changes first (the archive must match a commit)"; }
    BRANCH="$(git rev-parse --abbrev-ref HEAD)"
    [[ "$BRANCH" == "main" ]] || printf '  \033[33m⚠ on branch %s, not main\033[0m\n' "$BRANCH"
    pass "working tree clean ($BRANCH @ $(git rev-parse --short HEAD))"

    ! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || fail "tag $TAG already exists: $VERSION ($BUILD) was released. Raise the version with scripts/bump-version.sh"
    # The highest build number among the archives named "FloatDraft <version> (<build>).xcarchive".
    HIGHEST="$(find "$ARCHIVES_ROOT" -maxdepth 2 -name 'FloatDraft * (*).xcarchive' 2>/dev/null \
        | sed -nE 's/.*\(([0-9]+)\)\.xcarchive$/\1/p' | sort -n | tail -1)"
    if [[ -n "$HIGHEST" && "$BUILD" -le "$HIGHEST" ]]; then
        fail "build $BUILD is not higher than the last archived build ($HIGHEST). Run scripts/bump-version.sh --build, or scripts/release.sh --after-upload if $BUILD was uploaded"
    fi
    pass "build $BUILD is new (last archived: ${HIGHEST:-none})"

    swift scripts/asc.swift check >build/logs/asc-check.log 2>&1 || { cat build/logs/asc-check.log; fail "fix docs/APP_STORE.md"; }
    pass "docs/APP_STORE.md has the texts and release notes for $VERSION"

    if has_asc_key; then
        swift scripts/asc.swift preflight || fail "App Store Connect is not ready for this build"
    else
        printf '  \033[33m⚠ no App Store Connect API key: the steps after the upload are left to you\033[0m\n'
    fi

    step "Verification gate (scripts/verify.sh)"
    scripts/verify.sh

    step "Archive and upload"
    scripts/archive.sh --upload \
        || fail "if the archive was made but the upload failed: scripts/archive.sh --upload-existing, then scripts/release.sh --after-upload
    (if App Store Connect then says the bundle version must be higher, run scripts/bump-version.sh --build, commit and start over)"
    pass "uploaded $VERSION ($BUILD)"
fi

step "Git tag"
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    pass "$TAG already exists"
else
    git tag -a "$TAG" -m "FloatDraft $VERSION ($BUILD)"
    pass "tagged $(git rev-parse --short HEAD) as $TAG (local only; publish it with: git push origin $TAG)"
fi

if ! has_asc_key; then
    cat <<EOF

Uploaded. The rest is done in App Store Connect (https://appstoreconnect.apple.com › Apps › FloatDraft):
  1. Wait for the email saying build $BUILD has completed processing (5–30 minutes)
  2. Add macOS version $VERSION (the "+" next to the macOS app), and select build $BUILD
  3. Paste the texts from docs/APP_STORE.md (§3 and the review notes in §5) for Japanese and English
  4. Add for Review › Submit for Review
To do these automatically next time, set up an API key (docs/RELEASING.md).
EOF
    exit 0
fi

step "App Store Connect"
swift scripts/asc.swift prepare
if [[ $SUBMIT -eq 1 ]]; then
    step "Submit for review"
    swift scripts/asc.swift submit
fi
