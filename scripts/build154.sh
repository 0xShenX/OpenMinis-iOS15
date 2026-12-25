#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="$(xcode-select -p)"
if [[ -n "${MINIS_HOST_TOOLS:-}" ]]; then
  export PATH="$MINIS_LLVM_BIN:$MINIS_HOST_TOOLS/bin:$PATH"
  export PKG_CONFIG_PATH="$MINIS_HOST_TOOLS/lib/pkgconfig"
  pkg-config --modversion libarchive
else
  export PATH="$(brew --prefix llvm)/bin:$(brew --prefix lld)/bin:$PATH"
fi
export RUNNER_TEMP="$(mktemp -d)"
export NATIVE_CXX_SHA=1648fc13a04a90521a2ef3887885ef2506208605
export ONNX_URL=https://github.com/helloooideeeeea/RealTimeCutVADLibraryForXCFramework/releases/download/v1.0.0/onnxruntime.xcframework.zip
export ONNX_SHA256=498ba860229e0ce45e6983ce44478a836b0c0763451ed37a8b1f8e74a8a0dc1f
export APM_URL=https://github.com/helloooideeeeea/RealTimeCutVADLibraryForXCFramework/releases/download/v1.0.0/webrtc_audio_processing.xcframework.zip
export APM_SHA256=3ee3d36e9207a09fa3133c405f08a49a0d023f173ee5b4a47c047362aba56856
git submodule update --init --recursive deps/ish
test "$(git -C deps/ish rev-parse HEAD)" = 8a61cd5d3a6e226d6a56cfd556123b8658225f69
if [[ ! -e src/ios/Configs/ProviderCustomization.xcconfig ]]; then
  cp src/ios/Configs/ProviderCustomization.xcconfig.example src/ios/Configs/ProviderCustomization.xcconfig
fi
if [[ "${RESTORED:-}" != true || ! -f deps/resources/alpine-rootfs.zip ]]; then
  for script in build_lame build_ffmpeg build_ish prepare_alpine_rootfs build_rclone_ios build_vad_framework; do
    bash "deps/$script.sh"
  done
fi
if [[ "${1:-}" == "--dependencies-only" ]]; then
  exit 0
fi
mkdir -p build154
out="$(pwd)/build154"
swift_flags=()
if [[ "$(xcrun --sdk iphoneos --show-sdk-version)" == 26.* ]]; then
  swift_flags=('SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) MINIS_XCODE26')
fi
xcodebuild -project src/ios/Minis.xcodeproj -scheme Minis -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$out/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO "${swift_flags[@]}" build -quiet
stage="$(mktemp -d)"
app="$stage/Payload/Minis.app"
mkdir -p "$stage/Payload"
ditto "$out/DerivedData/Build/Products/Release-iphoneos/Minis.app" "$app"
for fw in "$app"/Frameworks/*.framework "$app"/Frameworks/*.dylib; do
  if [[ -e "$fw" ]]; then codesign --force --sign - --timestamp=none "$fw"; fi
done
codesign --force --sign - --timestamp=none --entitlements src/ios/ShareExtension/ShareExtension.entitlements "$app/PlugIns/MinisShare.appex"
codesign --force --sign - --timestamp=none --entitlements scripts/ios154-trollstore.plist "$app"
codesign --verify --deep --strict "$app"
python3 scripts/check154.py "$app"
ipa="$out/Minis-1.16-iOS15.4-TrollStore.ipa"
(cd "$stage" && /usr/bin/zip -qry "$stage/result.ipa" Payload)
unzip -tq "$stage/result.ipa"
mv "$stage/result.ipa" "$ipa"
shasum -a 256 "$ipa"
