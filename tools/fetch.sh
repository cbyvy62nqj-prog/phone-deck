#!/bin/bash
# Downloads the Android build tools into this folder and checks them. Google's two are under the Android SDK licence.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p dl jdk bt platform
g=https://dl.google.com/android/repository
get(){ [ -f "dl/$1" ] || curl -fsSL --retry 3 -o "dl/$1" "$2"; echo "$4  dl/$1" | shasum -a "$3" -c -; }
get jdk.tgz "https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_aarch64_mac_hotspot_17.0.21.1_2.tar.gz" 256 2a88ccb044a8fb00957be93245da6357c11b55717511509d147cbcc5d93b2109 & a=$!
get bt.zip $g/build-tools_r34-macosx.zip 1 00e1301387028f33753e38274401694e1a27c62f & b=$!
get platform.zip $g/platform-34-ext7_r03.zip 1 1f2e9478d6a7601425ceaa553311dc43191f103d & c=$!
wait $a; wait $b; wait $c
tar xzf dl/jdk.tgz -C jdk --strip-components 1; unzip -qo dl/bt.zip -d bt; unzip -qo dl/platform.zip -d platform
ls bt/*/aapt2 bt/*/d8 bt/*/apksigner platform/*/android.jar jdk/Contents/Home/bin/javac
rm -r dl
