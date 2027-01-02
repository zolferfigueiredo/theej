#!/bin/bash
# Runs the tests, builds TheeJ.app and writes dist/TheeJ-<version>.dmg.
# `./scripts/build.sh app` stops at the unsigned dist/dmg/TheeJ.app, and `./scripts/build.sh dmg` signs that app and makes the DMG.
# `./scripts/build.sh --fast`, for run.sh, is a debug build for this Mac only, without the tests, in .cache/run/TheeJ.app.
# Every intermediate (SwiftPM build, caches, module cache, TMPDIR) lives under .cache/: a .cache/build.* dir deleted on
# exit, or .cache/run, which stays so the next debug build is quick.
set -e
cd "$(dirname "$0")/.."
MODE=${1:-all}

VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
DMG="dist/TheeJ-$VERSION.dmg"
# A real .app, so macOS has an icon to show in System Settings, Activity Monitor and Finder.
APP=dist/dmg/TheeJ.app

if [ "$MODE" != dmg ]; then
mkdir -p .cache
if [ "$MODE" = --fast ]; then
    WORK="$PWD/.cache/run"
    APP="$WORK/TheeJ.app"
else
    WORK=$(mktemp -d "$PWD/.cache/build.XXXXXX")
    trap 'rm -rf "$WORK"' EXIT
    trap 'exit 130' INT TERM
fi
export TMPDIR="$WORK/tmp" SWIFTPM_MODULECACHE_OVERRIDE="$WORK/modules" CLANG_MODULE_CACHE_PATH="$WORK/modules"
mkdir -p "$TMPDIR"
SWIFT_OPTS=(--scratch-path "$WORK/build" --cache-path "$WORK/cache" --config-path "$WORK/config"
            --security-path "$WORK/security" --manifest-cache none)

# Otherwise one universal binary, so the same app runs on Apple Silicon and Intel. Package.swift sets macOS 14 as the
# oldest.
if [ "$MODE" = --fast ]; then
    FLAGS=()
else
    # In a release, only when the pull request's checks didn't pass on these very files: ci.yml leaves a mark named after the
    # files it tested. By hand, always.
    tested() {
        [ "${GITHUB_ACTIONS:-}" = true ] || return 1
        local marks
        marks=$(gh api "repos/$GITHUB_REPOSITORY/actions/artifacts?name=tested-$(git rev-parse 'HEAD^{tree}')" \
            --jq '[.artifacts[] | select((.expired | not) and .workflow_run.head_repository_id == .workflow_run.repository_id)] | length') || return 1
        [ "$marks" -gt 0 ]
    }
    if tested; then
        echo "The pull request's checks passed on these very files, so the tests don't run again."
    else
        swift test "${SWIFT_OPTS[@]}"
    fi
    FLAGS=(-c release --arch arm64 --arch x86_64)
    rm -rf dist/dmg
fi
swift build "${FLAGS[@]}" "${SWIFT_OPTS[@]}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# A new file rather than cp over the old one: macOS remembers the old binary's signature for that
# file, and kills the new one the moment it runs (Killed: 9, when making the icons just below).
rm -f "$APP/Contents/MacOS/TheeJ"
# SwiftPM records the oldest macOS as the SDK too, and macOS 26 and later draw an app built with an older SDK in
# their old look: lighter buttons, and Settings' tabs darker than the page. The SDK it is really built with goes
# in instead, and the oldest macOS stays. Signed again ad hoc at once: the icons below run it.
BIN="$(swift build "${FLAGS[@]}" "${SWIFT_OPTS[@]}" --show-bin-path)/TheeJ"
OLDEST=$(vtool -show-build "$BIN" | awk '/minos/ { print $2; exit }')
vtool -set-build-version macos "$OLDEST" "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "$APP/Contents/MacOS/TheeJ" "$BIN"
codesign --force --sign - "$APP/Contents/MacOS/TheeJ"
# iconutil packs every file in the folder, so sizes left over from older builds would ride along.
rm -rf "$WORK/AppIcon.iconset"
"$APP/Contents/MacOS/TheeJ" --iconset "$WORK/AppIcon.iconset"
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$WORK/AppIcon.iconset"

cp Info.plist "$APP/Contents/"

if [ "$MODE" != --fast ]; then
    # The DMG window's background lives inside the app, before codesign so the signature covers it, and the DMG shows
    # nothing but the app and Applications.
    swift -module-cache-path "$WORK/modules" Icon/make-dmg-background.swift "$WORK/bg"
    tiffutil -cathidpicheck "$WORK/bg/background.png" "$WORK/bg/background@2x.png" -out "$APP/Contents/Resources/dmg-background.tiff"
fi
fi

if [ "$MODE" = --fast ]; then
    # A certificate rather than ad hoc gives TheeJ a Team ID, which Login Items needs to show its name
    # and icon instead of "unidentified developer".
    if ! codesign --force --sign "Apple Development" "$APP" 2>/dev/null; then
        codesign --force --sign - "$APP"
        echo "No Apple Development certificate found, so signed ad hoc."
    fi
    echo "Built: $APP"
    exit 0
fi
[ "$MODE" != app ] || exit 0
[ -d "$APP" ] || { echo "$APP is missing: run ./scripts/build.sh app first." >&2; exit 1; }

# Notarization requires the hardened runtime and a secure timestamp. Without SIGN_ID the app is signed ad hoc.
codesign --force --options runtime ${SIGN_ID:+--timestamp} --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict "$APP"
ln -sfn /Applications dist/dmg/Applications

# The window's layout (background, icon spots) as Finder saved it, so no Finder window opens while a release builds.
# scripts/dmg-layout.sh makes it again when the background or the icon spots change.
cp dmg/layout.DS_Store dist/dmg/.DS_Store
hdiutil create -quiet -volname TheeJ -srcfolder dist/dmg -format UDZO -ov "$DMG"
echo "Built $(pwd)/$DMG"
