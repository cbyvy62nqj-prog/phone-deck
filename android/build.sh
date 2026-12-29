#!/bin/bash
# Builds android/PhoneDeck.apk with the tools in ../tools (run ../tools/fetch.sh once to get them).
set -euo pipefail
cd "$(dirname "$0")"
export JAVA_HOME="$PWD/../tools/jdk/Contents/Home"; export PATH="$JAVA_HOME/bin:$PATH"
BT=$(dirname ../tools/bt/*/aapt2); JAR=$(ls ../tools/platform/*/android.jar)
rm -rf out; mkdir -p out/c out/d; cp ../icons.js assets/
"$BT/aapt2" compile --dir res -o out/res.zip
"$BT/aapt2" link -o out/a.apk -I "$JAR" --manifest AndroidManifest.xml -A assets out/res.zip
javac -nowarn -source 11 -target 11 -classpath "$JAR" -d out/c $(find src -name '*.java') 2>&1 | grep -v '^warning\|^Note\|^[0-9]* warning' || true
"$BT/d8" --release --min-api 30 --lib "$JAR" --output out/d $(find out/c -name '*.class')
(cd out/d && zip -q ../a.apk classes.dex)
"$BT/zipalign" -f 4 out/a.apk out/b.apk
# Keep this key: Android only accepts updates signed with the same one.
[ -f key.jks ] || (umask 077; keytool -genkeypair -keystore key.jks -storepass phonedeck -alias k -keyalg RSA -keysize 2048 -validity 20000 -dname "CN=Phone Deck" 2>/dev/null)
"$BT/apksigner" sign --ks key.jks --ks-pass pass:phonedeck --out PhoneDeck.apk out/b.apk
rm -rf out PhoneDeck.apk.idsig; ls -l PhoneDeck.apk
