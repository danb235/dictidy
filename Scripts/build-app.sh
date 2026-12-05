#!/usr/bin/env bash
# Builds Dictidy and assembles a runnable Dictidy.app bundle (no Xcode required).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP_NAME="Dictidy"
APP_DIR="$APP_NAME.app"

echo "==> Resolving packages..."
swift package resolve

# KeyboardShortcuts 1.15.0 localizes its recorder UI via Bundle.module. SwiftPM's generated
# resource accessor looks beside Bundle.main.bundleURL, which is `Dictidy.app` for our hand-assembled
# app bundle. macOS code signing rejects arbitrary files in the app root, so teach the package checkout
# to prefer the conventional signed-app resource location (`Contents/Resources`) before falling back to
# SwiftPM's generated `.module` bundle for unbundled/dev runs.
KS_UTILITIES=".build/checkouts/KeyboardShortcuts/Sources/KeyboardShortcuts/Utilities.swift"
if [ -f "$KS_UTILITIES" ] && ! grep -q "dictidyKeyboardShortcutsLocalizationBundle" "$KS_UTILITIES"; then
    echo "==> Patching KeyboardShortcuts resource lookup for app bundle..."
    perl -0pi -e 's#import Carbon\.HIToolbox\nimport SwiftUI#import Carbon.HIToolbox\nimport SwiftUI\n\nprivate let dictidyKeyboardShortcutsLocalizationBundle: Bundle = {\n\tif let url = Bundle.main.url(forResource: "KeyboardShortcuts_KeyboardShortcuts", withExtension: "bundle"),\n\t   let bundle = Bundle(url: url) {\n\t\treturn bundle\n\t}\n\n\treturn .module\n}()#' "$KS_UTILITIES"
    perl -0pi -e 's#NSLocalizedString\(self, bundle: \.module, comment: self\)#NSLocalizedString(self, bundle: dictidyKeyboardShortcutsLocalizationBundle, comment: self)#' "$KS_UTILITIES"
fi

# Host-arch build (arm64 on Apple Silicon). Universal (--arch arm64 --arch x86_64) is intentionally
# NOT used: it requires full Xcode's XCBuild, which the Command Line Tools lack, and Dictidy targets
# Apple Silicon (Metal-accelerated whisper). The CI release runner is arm64, so releases are arm64.
# From the macOS 27 SDK on, SwiftUI's @State and its siblings are macros whose compiler plugin ships
# only inside Xcode, so a Command Line Tools build fails with "cannot find '$name' in scope". When the
# plugin is missing, build against the newest older SDK the tools carry and use the native build
# system, which needs no Xcode either. Set SDKROOT yourself to override.
BUILD_FLAGS=""
DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [ -z "${SDKROOT:-}" ] && [ -d "$DEV_DIR/SDKs" ] \
    && [ ! -e "$DEV_DIR/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" ]; then
    SDK_MAJOR="$(xcrun --show-sdk-version 2>/dev/null | cut -d. -f1)"
    if [ "${SDK_MAJOR:-0}" -ge 27 ]; then
        OLDER_SDK="$(ls -d "$DEV_DIR"/SDKs/MacOSX[0-9]*.sdk 2>/dev/null \
            | awk -F'MacOSX|[.]sdk' '{ split($2, v, "."); if (v[1] < 27) print v[1] * 1000 + v[2], $0 }' \
            | sort -n | tail -1 | cut -d' ' -f2-)"
        if [ -n "$OLDER_SDK" ]; then
            echo "==> Command Line Tools lack the SwiftUI macro plugin; building against $(basename "$OLDER_SDK")."
            export SDKROOT="$OLDER_SDK"
            BUILD_FLAGS="--build-system native"
        else
            echo "ERROR: The macOS ${SDK_MAJOR} Command Line Tools SDK needs Xcode's SwiftUI macro plugin, and no" >&2
            echo "       older SDK is installed. Install Xcode and run: sudo xcode-select -s /Applications/Xcode.app" >&2
            exit 1
        fi
    fi
fi

echo "==> Building (${CONFIG})..."
# shellcheck disable=SC2086  # BUILD_FLAGS is intentionally word-split
swift build -c "$CONFIG" $BUILD_FLAGS

# shellcheck disable=SC2086
BIN_DIR="$(swift build -c "$CONFIG" $BUILD_FLAGS --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"
if [ ! -f "$BIN_PATH" ]; then
    echo "ERROR: Built binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Assembling ${APP_DIR}..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"   # the equalizer logo (CFBundleIconFile)

# SwiftPM resource bundles (e.g. KeyboardShortcuts's localizations). Assembling the .app by hand does
# NOT copy these, so copy any *.bundle from the build dir into the signed app's conventional resource
# location. The dependency patch above makes KeyboardShortcuts prefer this location at runtime.
for _rb in "$BIN_DIR"/*.bundle; do
    if [ -e "$_rb" ]; then
        cp -R "$_rb" "$APP_DIR/Contents/Resources/"
    fi
done

# Stamp the release version into the bundle (the release workflow sets DICTIDY_VERSION from the tag).
if [ -n "${DICTIDY_VERSION:-}" ]; then
    echo "==> Stamping version ${DICTIDY_VERSION}..."
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${DICTIDY_VERSION}" "$APP_DIR/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${DICTIDY_VERSION}" "$APP_DIR/Contents/Info.plist"
fi

# Embed the whisper.cpp framework. It is a SwiftPM binaryTarget, so it is NOT
# copied into the bundle automatically. Copy it into Contents/Frameworks and point @rpath there;
# the executable links it as @rpath/<name>.framework/Versions/Current/<name>.
echo "==> Embedding whisper.framework..."
mkdir -p "$APP_DIR/Contents/Frameworks"
cp -R "$BIN_DIR/whisper.framework" "$APP_DIR/Contents/Frameworks/"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_DIR/Contents/MacOS/$APP_NAME" 2>/dev/null || true

IDENTITY_CN="Dictidy Self-Signed"
if security find-identity -p codesigning 2>/dev/null | grep -q "${IDENTITY_CN}"; then
    echo "==> Signing with stable identity '${IDENTITY_CN}' (grants survive rebuilds)..."
    codesign --force --deep --sign "${IDENTITY_CN}" --identifier com.opensource.dictidy "${APP_DIR}"
else
    echo "==> Ad-hoc signing. NOTE: Accessibility/Keychain grants will reset on every rebuild."
    echo "    Run ./Scripts/setup-signing.sh once to fix this permanently."
    codesign --force --deep --sign - --identifier com.opensource.dictidy "${APP_DIR}"
fi

echo "OK: Built ${APP_DIR}"
echo "  Launch it:  open ${APP_DIR}   (or ./Scripts/run.sh)"
echo "  Note: after the FIRST launch you must grant Accessibility access in"
echo "        System Settings > Privacy & Security > Accessibility."
