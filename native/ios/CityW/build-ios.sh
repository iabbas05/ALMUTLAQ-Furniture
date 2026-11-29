#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
check_dir="$(mktemp -d)"
trap 'rm -f "$check_dir/saved-rooms-check"; rmdir "$check_dir"' EXIT
xcrun --sdk macosx swiftc SavedRooms.swift CityWRoomGeometry.swift Checks/SavedRoomsCheck.swift \
  -o "$check_dir/saved-rooms-check"
"$check_dir/saved-rooms-check"

case "${1:-simulator}" in
  simulator)
    xcodebuild -project CityW.xcodeproj -target CityW -configuration Debug \
      -sdk iphonesimulator CONFIGURATION_BUILD_DIR="$PWD/build/simulator" CODE_SIGNING_ALLOWED=NO build
    ;;
  unsigned)
    xcodebuild -project CityW.xcodeproj -target CityW -configuration Release \
      -sdk iphoneos CONFIGURATION_BUILD_DIR="$PWD/build/device" CODE_SIGNING_ALLOWED=NO build
    python3 package_ipa.py build/device/CityW.app build/CityW_Preview_Unsigned.ipa
    ;;
  *) printf 'Usage: bash build-ios.sh [simulator|unsigned]\n' >&2; exit 2 ;;
esac
