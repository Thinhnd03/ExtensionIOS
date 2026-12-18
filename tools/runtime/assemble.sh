#!/bin/bash
# Puts zContainer's runtime, as built by its own Xcode project (LiveContainer.app), inside Extension.app:
#   Frameworks/  LiveContainerShared (the launcher, loaded by Extension's ExtensionMainC), LiveContainerSwiftUI (install,
#                sign, open: Extension talks to it through EXIPABridge), ZSign, TweakLoader, CydiaSubstrate, OpenSSL
#   PlugIns/     LiveProcess.appex (apps in windows)
#   Licenses/    the license texts (Cài đặt IPA → Giới thiệu)
#   <lang>.lproj/zContainer.strings   zContainer's own texts (errors), beside Extension's Localizable.strings
# then signs everything ad hoc with the entitlements (as zContainer's official IPA): Zeus signs it again when it
# installs it.
#
#   tools/runtime/assemble.sh <Extension.app> <LiveContainer.app>
set -euo pipefail
APP="$1"
LC="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
test -x "$APP/Extension" || { echo "no Extension.app at $APP"; exit 1; }
test -d "$LC/Frameworks/LiveContainerShared.framework" || { echo "no LiveContainerShared.framework in $LC"; exit 1; }

mkdir -p "$APP/Frameworks" "$APP/PlugIns"
for item in "$LC/Frameworks/"*; do
    name="$(basename "$item")"
    if [ -e "$APP/Frameworks/$name" ]; then
        echo "Frameworks/$name: already in Extension, kept"
    else
        cp -R "$item" "$APP/Frameworks/"
        echo "Frameworks/$name"
    fi
done
if [ -d "$LC/PlugIns/LiveProcess.appex" ]; then
    cp -R "$LC/PlugIns/LiveProcess.appex" "$APP/PlugIns/"
    echo "PlugIns/LiveProcess.appex"
else
    echo "warning: no LiveProcess.appex: apps open full screen only"
fi
if [ -d "$LC/Licenses" ]; then
    rm -rf "$APP/Licenses"
    cp -R "$LC/Licenses" "$APP/Licenses"
fi
[ -f "$LC/universal.js" ] && cp "$LC/universal.js" "$APP/"

# what apps inside need from the host's Info.plist (permission texts, networking, Zeus's marker)
python3 "$HERE/merge_info.py" "$APP/Info.plist" "$LC/Info.plist"

# zContainer's texts as their own table (its String.loc reads "zContainer" when the table exists)
for pair in "vi:vi" "en:en" "zh-Hans:zh-Hans" "zh-Hans:zh_CN"; do
    to="${pair%%:*}"; from="${pair##*:}"
    src="$LC/$from.lproj/Localizable.strings"
    if [ -f "$src" ] && [ ! -f "$APP/$to.lproj/zContainer.strings" ]; then
        mkdir -p "$APP/$to.lproj"
        cp "$src" "$APP/$to.lproj/zContainer.strings"
        echo "$to.lproj/zContainer.strings (from $from)"
    fi
done
test -f "$APP/en.lproj/zContainer.strings" || echo "warning: no English zContainer.strings: its errors show as keys"

# the LiveProcess extension carries the host's bundle ID and app group
if [ -d "$APP/PlugIns/LiveProcess.appex" ]; then
    /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/PlugIns/LiveProcess.appex/Info.plist"
fi

# ad hoc signatures, inside out: frameworks and dylibs, the extension, then the app
find "$APP/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) -print0 | while IFS= read -r -d '' item; do
    codesign --force --sign - --timestamp=none "$item"
done
if [ -d "$APP/PlugIns/LiveProcess.appex" ]; then
    codesign --force --sign - --timestamp=none --entitlements "$HERE/LiveProcess.entitlements" "$APP/PlugIns/LiveProcess.appex"
fi
codesign --force --sign - --timestamp=none --entitlements "$HERE/Extension.entitlements" "$APP"
codesign --verify --deep --verbose=1 "$APP" || true
codesign -d --entitlements - --xml "$APP" | head -c 400; echo
