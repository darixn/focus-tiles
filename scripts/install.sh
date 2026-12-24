#!/bin/bash
# Builds and copies the app to ~/Applications, replacing the installed copy.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

scripts/build.sh
dest="$HOME/Applications/$APP_NAME.app"
mkdir -p "$HOME/Applications"
# Refuse while any copy of this app is running, including one under an earlier name.
for app in "$HOME/Applications"/*.app; do
    [[ -f "$app/Contents/Info.plist" ]] || continue
    [[ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null)" == "$BUNDLE_ID" ]] || continue
    name="$(basename "$app" .app)"
    if pgrep -xq "$name"; then
        echo "$name is running. Quit it from its menu, then run this again." >&2
        exit 1
    fi
    # A copy under an earlier name would compete for the same layouts and hotkeys.
    if [[ "$app" != "$dest" ]]; then
        rm -rf "$app"
        echo "Removed the old $app"
    fi
done
rm -rf "$dest"
ditto "build/$APP_NAME.app" "$dest"
echo "Installed $dest"
