#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc Sources/Models.swift Tests/main.swift -o build/check
build/check Tests/Fixture.json
xcodebuild -project GoTV.xcodeproj -scheme GoTV -configuration Debug -destination 'generic/platform=tvOS Simulator' -derivedDataPath build/Data CODE_SIGNING_ALLOWED=NO build
app=build/Data/Build/Products/Debug-appletvsimulator/GoTV.app
test -s "$app/GoTV"
test -s "$app/Assets.car"
test -s "$app/PrivacyInfo.xcprivacy"
test -s "$app/Viewer.txt"
ditto -c -k --keepParent "$app" build/GO-TV-Simulator.zip
