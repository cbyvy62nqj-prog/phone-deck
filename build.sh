#!/bin/bash
# Builds "Phone Deck.app" next to this script. Quit the running copy first.
# RELEASE=1 builds for Intel and Apple silicon and leaves out your own certificate, which carries your email address.
set -euo pipefail
cd "$(dirname "$0")"
A="${OUT:-Phone Deck.app}"
rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
one(){ swiftc -O -swift-version 5 -file-prefix-map "$PWD=." -module-name PhoneDeck -target "$1-apple-macos15.0" main.swift Secure.swift Pairing.swift Chats.swift -o "$T/$1"; }
if [ -n "${RELEASE:-}" ]; then one arm64 & p=$!; one x86_64; wait $p; lipo -create "$T/arm64" "$T/x86_64" -o "$A/Contents/MacOS/PhoneDeck"; strip -x "$A/Contents/MacOS/PhoneDeck"
else one "$(uname -m)"; cp "$T/$(uname -m)" "$A/Contents/MacOS/PhoneDeck"; fi
cp editor.html icons.js "$A/Contents/Resources/"
[ -f android/PhoneDeck.apk ] && cp android/PhoneDeck.apk "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.cbyvy62nqj-prog.phonedeck</string>
<key>CFBundleName</key><string>Phone Deck</string>
<key>CFBundleExecutable</key><string>PhoneDeck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>PhoneAppVersion</key><integer>$(sed -n 's/.*versionCode="\([0-9]*\)".*/\1/p' android/AndroidManifest.xml)</integer>
<key>NSLocalNetworkUsageDescription</key><string>So your phone can find this Mac over Wi-Fi.</string>
<key>NSBonjourServices</key><array><string>_phonedeck._tcp</string></array>
<key>NSAppleEventsUsageDescription</key><string>To switch dark mode on and off.</string>
</dict></plist>
P
# A real certificate keeps the Accessibility permission across rebuilds; ad-hoc is the fallback.
ID=
[ -n "${RELEASE:-}" ] || ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$A"
echo "Built $A"
