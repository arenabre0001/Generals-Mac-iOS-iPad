
#!/bin/bash
# Build an unsigned development IPA for GeneralsXZH.
# No Apple certificate, provisioning profile or game assets required.

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
BUILD_DIR="$ROOT/build/ios-vulkan"
IOS_DIR="$ROOT/ios"
OUT_DIR="$ROOT/build/ios-package"
APP_NAME="GeneralsXZH"

GAME_BIN="$BUILD_DIR/GeneralsMD/GeneralsXZH.app/GeneralsXZH"
DERIVED="$IOS_DIR/build"

echo "==> Checking engine"
if [[ ! -f "$GAME_BIN" ]]; then
    echo "ERROR: Engine not found: $GAME_BIN"
    exit 1
fi

echo "==> Generating Xcode project"

cd "$IOS_DIR"
xcodegen generate --quiet

echo "==> Building unsigned iOS wrapper"

xcodebuild \
    -project "$IOS_DIR/$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build

SHELL_APP="$DERIVED/Build/Products/Release-iphoneos/$APP_NAME.app"

if [[ ! -d "$SHELL_APP" ]]; then
    echo "ERROR: Wrapper app was not created"
    exit 1
fi

echo "==> Preparing app"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

APP="$OUT_DIR/$APP_NAME.app"
cp -R "$SHELL_APP" "$APP"

echo "==> Adding the same icon used by the iOS home-screen shortcut"
LOGO="$ROOT/ios/Stub/Assets.xcassets/AppIcon.appiconset/icon.png"
if [[ ! -f "$LOGO" ]]; then
    echo "ERROR: iOS app icon not found: $LOGO"
    exit 1
fi
cp "$LOGO" "$APP/generalsx-launcher-logo.png"

echo "==> Installing Generals engine"

cp "$GAME_BIN" "$APP/$APP_NAME"
chmod +x "$APP/$APP_NAME"

# Find the iOS-built runtime libraries dynamically.
# -L follows symbolic links so versioned dylibs can be found.
find_lib() {
    local name="$1"
    local result

    result="$(find -L "$BUILD_DIR" -type f -name "$name" -print -quit)"

    if [[ -z "$result" ]]; then
        echo "ERROR: Required library not found: $name"
        exit 1
    fi

    echo "$result"
}

echo "==> Embedding runtime libraries"

mkdir -p "$APP/Frameworks"
for name in \
    libdxvk_d3d8.0.dylib \
    libdxvk_d3d9.0.dylib \
    libSDL3.0.dylib \
    libSDL3_image.0.dylib \
    libopenal.1.24.2.dylib
do
    LIB="$(find_lib "$name")"
    cp "$LIB" "$APP/Frameworks/"
    echo "Embedded: $name"
done

# Match OpenAL's install name.
if [[ -f "$APP/Frameworks/libopenal.1.24.2.dylib" ]]; then
    mv "$APP/Frameworks/libopenal.1.24.2.dylib" \
       "$APP/Frameworks/libopenal.1.dylib"
fi

# GameSpy is optional.
GAMESPY="$(find "$BUILD_DIR" -type f -name 'libgamespy.dylib' -print -quit || true)"

if [[ -n "$GAMESPY" ]]; then
    cp "$GAMESPY" "$APP/Frameworks/"
    echo "Embedded: libgamespy.dylib"
fi

echo "==> Embedding MoltenVK"

MVK="${GX_MOLTENVK:-}"

if [[ -z "$MVK" || ! -d "$MVK" ]]; then
    echo "ERROR: MoltenVK.framework not found."
    echo "Set GX_MOLTENVK to its iOS framework directory."
    exit 1
fi

cp -R "$MVK" "$APP/Frameworks/MoltenVK.framework"

echo "==> Adding runtime search path"

install_name_tool \
    -add_rpath "@executable_path/Frameworks" \
    "$APP/$APP_NAME" 2>/dev/null || true

echo "==> Removing signing remnants"

rm -rf "$APP/_CodeSignature"
rm -f "$APP/embedded.mobileprovision"

echo "==> Creating unsigned IPA"

mkdir -p "$OUT_DIR/Payload"
mv "$APP" "$OUT_DIR/Payload/"

cd "$OUT_DIR"

ditto -c -k --sequesterRsrc --keepParent \
    Payload \
    "$ROOT/GeneralsXZH-Dev-Unsigned.ipa"

echo "==> Checking IPA"
unzip -t "$ROOT/GeneralsXZH-Dev-Unsigned.ipa"

echo "========================================"
echo "UNSIGNED IPA CREATED"
echo "$ROOT/GeneralsXZH-Dev-Unsigned.ipa"
echo "========================================"
