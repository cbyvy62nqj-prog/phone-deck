#!/bin/bash
# Makes release/: the Mac app, the Android app and their checksums. Uploads nothing.
set -euo pipefail
cd "$(dirname "$0")"
./android/build.sh >/dev/null
rm -rf release; mkdir release
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
RELEASE=1 OUT="$W/Phone Deck.app" ./build.sh
ditto -c -k --norsrc --keepParent "$W/Phone Deck.app" release/PhoneDeck-mac.zip
cp android/PhoneDeck.apk release/PhoneDeck-android.apk
(cd release && shasum -a 256 PhoneDeck-* > SHA256SUMS.txt); ls -l release
