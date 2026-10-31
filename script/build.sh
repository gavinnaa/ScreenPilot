#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p work
mode="${1:-device}"
case "$mode" in
  core)
    export CLANG_MODULE_CACHE_PATH="$PWD/work/ModuleCache"
    export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/work/ModuleCache"
    swift test --scratch-path work/swift-build --cache-path work/swift-cache
    ;;
  device|test-build|simulator)
    sdk=iphoneos
    destination='generic/platform=iOS'
    action=build
    derived=work/DerivedData
    if [[ "$mode" == simulator ]]; then
      sdk=iphonesimulator
      destination='generic/platform=iOS Simulator'
      derived=work/SimulatorDerivedData
    fi
    if [[ "$mode" == test-build ]]; then action=build-for-testing; fi
    xcodebuild -project ScreenPilot.xcodeproj -scheme ScreenPilot -sdk "$sdk" \
      -destination "$destination" -derivedDataPath "$derived" \
      -clonedSourcePackagesDirPath work/SourcePackages CODE_SIGNING_ALLOWED=NO "$action"
    ;;
  *)
    print -u2 'Usage: ./script/build.sh [device|simulator|test-build|core]'
    exit 2
    ;;
esac
