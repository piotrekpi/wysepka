#!/bin/bash
# Builds build/Wysepka.app. Needs only the Xcode Command Line Tools.
#
#   scripts/build-app.sh              for this Mac
#   UNIVERSAL=1 scripts/build-app.sh  for Apple silicon and Intel
#   VERSION=1.2.3 ...                 sets the version number
set -euo pipefail
cd "$(dirname "$0")/.."

MIN_MACOS=14.0
APP=build/Wysepka.app
ARCHS=("$(uname -m)")
if [[ "${UNIVERSAL:-0}" == 1 ]]; then ARCHS=(arm64 x86_64); fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

echo "==> App (${ARCHS[*]})"
BINARIES=()
for arch in "${ARCHS[@]}"; do
  options=(-c release --product Wysepka --triple "$arch-apple-macosx$MIN_MACOS")
  swift build "${options[@]}"
  BINARIES+=("$(swift build "${options[@]}" --show-bin-path)/Wysepka")
done
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/Wysepka"

echo "==> Media adapter"
ADAPTER=Vendor/mediaremote-adapter
FRAMEWORK="$APP/Contents/Frameworks/MediaRemoteAdapter.framework"
VERSIONED="$FRAMEWORK/Versions/A"
mkdir -p "$VERSIONED/Resources"
# Always universal: it is loaded by the system's perl, not by the app.
clang -dynamiclib -fobjc-arc -fvisibility=default -O2 -w \
  -arch arm64 -arch x86_64 "-mmacosx-version-min=$MIN_MACOS" \
  -I "$ADAPTER/include" -I "$ADAPTER/src" \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter \
  "$ADAPTER"/src/adapter/*.m "$ADAPTER"/src/private/*.m "$ADAPTER"/src/utility/*.m \
  -o "$VERSIONED/MediaRemoteAdapter"
cat > "$VERSIONED/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
	<key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string>
	<key>CFBundleName</key><string>MediaRemoteAdapter</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>0.1</string>
	<key>CFBundleVersion</key><string>0.1.0</string>
</dict>
</plist>
PLIST
ln -s A "$FRAMEWORK/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$FRAMEWORK/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$FRAMEWORK/Resources"

echo "==> Bundle"
cp "$ADAPTER/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"
cp "$ADAPTER/LICENSE" "$APP/Contents/Resources/mediaremote-adapter-LICENSE.txt"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/en.lproj Resources/pl.lproj "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [[ -n "${VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
fi

# Without a paid developer account the signature is "ad hoc": good enough to run, but macOS
# asks for confirmation when the app was downloaded.
IDENTITY="${SIGN_IDENTITY:--}"
codesign --force --sign "$IDENTITY" "$FRAMEWORK"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
echo "Done: $APP"
