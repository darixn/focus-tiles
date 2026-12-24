#!/bin/bash
# Compiles, assembles build/<name>.app and signs it with the hardened runtime.
#   scripts/build.sh            sign with your Apple Development (or Developer ID) identity
#   scripts/build.sh --adhoc    compile check only; rebuilds lose the Accessibility grant
# Set SIGN_IDENTITY to choose a specific certificate.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

identity="${SIGN_IDENTITY:-}"
if [[ "${1:-}" == "--adhoc" ]]; then
    identity="-"
elif [[ -z "$identity" ]]; then
    list="$(security find-identity -v -p codesigning)"
    for kind in "Apple Development" "Developer ID Application"; do
        identity="$(awk -v k="\"$kind" 'index($0, k) { print $2; exit }' <<<"$list")"
        [[ -n "$identity" ]] && break
    done
fi
if [[ -z "$identity" ]]; then
    echo "No signing identity found. In Xcode: Settings > Accounts, add your Apple ID," >&2
    echo "then Manage Certificates > + > Apple Development. Or set SIGN_IDENTITY." >&2
    exit 1
fi

swift build -c release --product App
bin="$(swift build -c release --show-bin-path)"

app="build/$APP_NAME.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp "$bin/App" "$app/Contents/MacOS/$APP_NAME"
sed -e "s/@APP_NAME@/$APP_NAME/g" -e "s/@BUNDLE_ID@/$BUNDLE_ID/g" -e "s/@VERSION@/$VERSION/g" \
    Resources/Info.plist > "$app/Contents/Info.plist"

# Metadata that lets macOS offer the Focus Filter. The tool ships with Xcode, not with
# the Command Line Tools, so without it the app builds but has no filter.
if processor="$(xcrun --find appintentsmetadataprocessor 2>/dev/null)"; then
    work="$PWD/.build/appintents"
    rm -rf "$work" && mkdir -p "$work"
    sdk="$(xcrun --show-sdk-path)"
    target="$(uname -m)-apple-macos14.0"
    echo '["AppIntent","SetFocusFilterIntent","AppEntity","EntityQuery"]' > "$work/protocols.json"
    xcrun swiftc -emit-object -parse-as-library -whole-module-optimization -module-name App \
        -swift-version 5 -target "$target" -sdk "$sdk" \
        -emit-const-values-path "$work/App.swiftconstvalues" \
        -Xfrontend -const-gather-protocols-file -Xfrontend "$work/protocols.json" \
        Sources/App/FocusFilter.swift -o "$work/FocusFilter.o"
    echo "$PWD/Sources/App/FocusFilter.swift" > "$work/sources.txt"
    echo "$work/App.swiftconstvalues" > "$work/constvalues.txt"
    "$processor" --output "$PWD/$app/Contents/Resources" --module-name App --sdk-root "$sdk" \
        --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
        --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
        --platform-family macOS --deployment-target 14.0 --target-triple "$target" \
        --binary-file "$PWD/$app/Contents/MacOS/$APP_NAME" \
        --source-file-list "$work/sources.txt" --swift-const-vals-list "$work/constvalues.txt" \
        --force >"$work/processor.log" 2>&1 || { cat "$work/processor.log" >&2; exit 1; }
else
    echo "Xcode not found: building without the Focus Filter."
fi

# No entitlements file: no App Sandbox and no hardened runtime exceptions.
codesign --force --options runtime --timestamp=none --sign "$identity" "$app"
codesign --verify --strict "$app"
echo "Built $app"
