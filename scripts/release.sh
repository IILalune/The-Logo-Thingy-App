#!/bin/bash
set -euo pipefail

usage() {
    printf 'Usage: %s --local|--sandbox-release|--distribution VERSION BUILD OUTPUT_DIRECTORY\n' "${0##*/}" >&2
    printf 'Distribution requires LALUNE_DEVELOPER_ID, LALUNE_TEAM_ID, and LALUNE_NOTARY_PROFILE.\n' >&2
    exit 2
}

[[ $# == 4 ]] || usage
mode=$1
version=$2
build=$3
output=$4
[[ $version =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && $build =~ ^[0-9]+$ ]] || usage
artifact_label=${LALUNE_ARTIFACT_LABEL:-$version}
[[ $artifact_label =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || usage

signing=(--force --sign - --options runtime)
case "$mode" in
    --local) suffix=' (Local)' ;;
    --sandbox-release) suffix='' ;;
    --distribution)
        : "${LALUNE_DEVELOPER_ID:?Set this to the Developer ID Application identity in Keychain.}"
        : "${LALUNE_TEAM_ID:?Set this to the same Apple team ID used for prior public releases.}"
        : "${LALUNE_NOTARY_PROFILE:?Set this to an existing notarytool Keychain profile.}"
        [[ $LALUNE_DEVELOPER_ID == 'Developer ID Application: '* && $LALUNE_TEAM_ID =~ ^[A-Z0-9]{10}$ ]] || usage
        if ! security find-identity -v -p codesigning | grep -F "\"$LALUNE_DEVELOPER_ID\"" >/dev/null; then
            printf 'The requested Developer ID Application identity is unavailable.\n' >&2
            exit 1
        fi
        signing=(--force --sign "$LALUNE_DEVELOPER_ID" --options runtime --timestamp)
        suffix=''
        ;;
    *) usage ;;
esac

if [[ ${LALUNE_SANDBOX_TEST:-0} == 1 ]]; then
    [[ $mode == --local ]] || { printf 'Sandbox experiment is restricted to local builds.\n' >&2; exit 1; }
    suffix=' (Sandbox Test)'
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
info_plist="$root/scripts/Info.plist"
name="$(plutil -extract CFBundleDisplayName raw "$info_plist")"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
destination="$output/$name $artifact_label$suffix.zip"
[[ ! -e $destination ]] || { printf 'Archive already exists: %s\n' "$destination" >&2; exit 1; }
dmg_destination="$output/$name $artifact_label$suffix.dmg"
[[ ! -e $dmg_destination ]] || { printf 'Disk image already exists: %s\n' "$dmg_destination" >&2; exit 1; }

stage="$(mktemp -d "${TMPDIR:-/tmp}/lalune-release.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
if [[ ${LALUNE_SANDBOX_TEST:-0} == 1 ]]; then
    bundle="$stage/$name Sandbox Test.app"
else
    bundle="$stage/$name.app"
fi
mkdir -p "$bundle/Contents/MacOS"
cp "$info_plist" "$bundle/Contents/Info.plist"
if [[ ${LALUNE_SANDBOX_TEST:-0} == 1 ]]; then
    plutil -replace CFBundleIdentifier -string 'local.lalunedoree.lid.sandboxtest' "$bundle/Contents/Info.plist"
    plutil -replace CFBundleName -string "$name Sandbox Test" "$bundle/Contents/Info.plist"
    plutil -replace CFBundleDisplayName -string "$name Sandbox Test" "$bundle/Contents/Info.plist"
fi
iconset="$stage/AppIcon.iconset"
mkdir -p "$iconset" "$bundle/Contents/Resources"
swift -module-cache-path "$stage/modules" "$root/scripts/make-icon.swift" "$stage/icon.png"
for spec in '16 icon_16x16.png' '32 icon_16x16@2x.png' \
            '32 icon_32x32.png' '64 icon_32x32@2x.png' \
            '128 icon_128x128.png' '256 icon_128x128@2x.png' \
            '256 icon_256x256.png' '512 icon_256x256@2x.png' \
            '512 icon_512x512.png' '1024 icon_512x512@2x.png'; do
    read -r pixels icon_name <<< "$spec"
    sips -z "$pixels" "$pixels" "$stage/icon.png" --out "$iconset/$icon_name" >/dev/null
done
if [[ -n ${LALUNE_PREBUILT_ICON:-} ]]; then
    cp "$LALUNE_PREBUILT_ICON" "$bundle/Contents/Resources/AppIcon.icns"
else
    iconutil -c icns "$iconset" -o "$bundle/Contents/Resources/AppIcon.icns"
fi
plutil -replace CFBundleShortVersionString -string "$version" "$bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$build" "$bundle/Contents/Info.plist"
swift_flags=(-module-cache-path "$stage/modules" -parse-as-library -O -target arm64-apple-macos27.0)
swiftc "${swift_flags[@]}" -D LID_POWER_HELPER "$root/work/LidPower.swift" "$root/work/LogoHardware.swift" \
    -o "$bundle/Contents/MacOS/LidPowerHelper"
swiftc "${swift_flags[@]}" "$root/work/LidLune.swift" "$root/work/LogoPWM.swift" \
    "$root/work/LogoHardware.swift" "$root/work/TypingInput.swift" "$root/work/LidPower.swift" \
    "$root/work/NotificationBanners.swift" "$root/work/MicrophoneInput.swift" \
    "$root/work/MusicInput.swift" \
    -o "$bundle/Contents/MacOS/LidLune"

if [[ ${LALUNE_SANDBOX_TEST:-0} == 1 || $mode == --sandbox-release || $mode == --distribution ]]; then
    bundle_id="$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")"
    codesign "${signing[@]}" --identifier "$bundle_id.helper" \
        --entitlements "$root/scripts/HelperSandboxTest.entitlements" "$bundle/Contents/MacOS/LidPowerHelper"
    codesign "${signing[@]}" --entitlements "$root/scripts/SandboxTestBacklight.entitlements" "$bundle"
else
    codesign "${signing[@]}" "$bundle/Contents/MacOS/LidPowerHelper"
    codesign "${signing[@]}" --entitlements "$root/scripts/App.entitlements" "$bundle"
fi
codesign --verify --deep --strict "$bundle"

if [[ $mode == --distribution ]]; then
    # Preserve the app identity that macOS uses for Input Monitoring across releases.
    requirement="anchor apple generic and identifier \"local.lalunedoree.lid\" and certificate leaf[subject.OU] = \"$LALUNE_TEAM_ID\""
    codesign --verify -R "$requirement" "$bundle"
    ditto -c -k --keepParent "$bundle" "$stage/notarize.zip"
    xcrun notarytool submit "$stage/notarize.zip" --keychain-profile "$LALUNE_NOTARY_PROFILE" --wait
    xcrun stapler staple "$bundle"
    xcrun stapler validate "$bundle"
fi

mkdir -p "$stage/zip-payload"
cp -R "$bundle" "$stage/zip-payload/"
if [[ ${LALUNE_SANDBOX_TEST:-0} == 1 ]]; then
    cp "$root/SANDBOX_TESTING.md" "$stage/zip-payload/Read Me First.md"
elif [[ $mode != --sandbox-release ]]; then
    cp "$root/INSTALL.txt" "$stage/zip-payload/Read Me First.txt"
    cp "$root/INSTALL.html" "$stage/zip-payload/Read Me First.html"
fi
cp "$root/MANUAL.html" "$stage/zip-payload/Manual.html"
ditto -c -k "$stage/zip-payload" "$stage/release.zip"
unzip -tq "$stage/release.zip"
mv -n "$stage/release.zip" "$destination"
[[ ! -e $stage/release.zip ]] || { printf 'Another process created %s\n' "$destination" >&2; exit 1; }
if [[ ${LALUNE_SKIP_DMG:-0} != 1 ]]; then
    mkdir -p "$stage/installer"
    cp -R "$bundle" "$stage/installer/"
    cp "$root/MANUAL.html" "$stage/installer/Manual.html"
    ln -s /Applications "$stage/installer/Applications"
    mkdir -p "$stage/installer/.background" "$stage/mount"
    swift -module-cache-path "$stage/modules" "$root/scripts/make-dmg-background.swift" "$stage/installer/.background/welcome.png"
    # A unique volume name prevents Finder from applying the layout to an
    # older, already-mounted test image with the same display name.
    hdiutil create -quiet -volname "$name $version" -srcfolder "$stage/installer" -format UDRW "$stage/writable.dmg"
    hdiutil attach -quiet -nobrowse -mountpoint "$stage/mount" "$stage/writable.dmg"
    if ! osascript "$root/scripts/style-dmg.applescript" "$stage/mount" "${bundle##*/}"; then
        hdiutil detach -quiet "$stage/mount"
        exit 1
    fi
    for attempt in {1..10}; do
        [[ -s "$stage/mount/.DS_Store" ]] && break
        sleep 1
    done
    if [[ ! -s "$stage/mount/.DS_Store" ]]; then
        printf 'Finder did not save the installer layout.\n' >&2
        hdiutil detach -quiet "$stage/mount"
        exit 1
    fi
    hdiutil detach -quiet "$stage/mount"
    hdiutil convert -quiet "$stage/writable.dmg" -format UDZO -imagekey zlib-level=9 -o "$stage/release.dmg"
    hdiutil verify -quiet "$stage/release.dmg"
    mv -n "$stage/release.dmg" "$dmg_destination"
    [[ ! -e $stage/release.dmg ]] || { printf 'Another process created %s\n' "$dmg_destination" >&2; exit 1; }
fi
printf '%s\n' "$destination"
if [[ ${LALUNE_SKIP_DMG:-0} != 1 ]]; then printf '%s\n' "$dmg_destination"; fi
