#!/bin/zsh
set -e

echo "🔨 Building LiveScript in release mode..."
swift build -c release

BIN_DIR=$(swift build -c release --show-bin-path)
APP_DIR="LiveScript.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"

echo "📦 Assembling ${APP_DIR} bundle from ${BIN_DIR}..."
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}"
mkdir -p "${CONTENTS_DIR}/Resources"

cp "${BIN_DIR}/LiveScript" "${MACOS_DIR}/LiveScript"
cp -R Resources/* "${CONTENTS_DIR}/Resources/" 2>/dev/null || true
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

echo "🔏 Signing application bundle with ad-hoc signature & entitlements..."
codesign --force --deep --sign - --entitlements "Resources/LiveScript.entitlements" "${APP_DIR}"

echo "✅ App bundle created successfully: ${APP_DIR}"

# 1. Package into ZIP distribution archive
echo "📦 Packaging ${APP_DIR} into LiveScript.zip..."
rm -f "LiveScript.zip"
ditto -c -k --sequesterRsrc --keepParent "${APP_DIR}" "LiveScript.zip"

# 2. Package into macOS DMG Disk Image with Applications symlink
echo "💿 Creating macOS DMG installer: LiveScript.dmg..."
DMG_STAGING=".dmg_staging"
rm -rf "${DMG_STAGING}" "LiveScript.dmg"
mkdir -p "${DMG_STAGING}"

cp -R "${APP_DIR}" "${DMG_STAGING}/"
ln -s /Applications "${DMG_STAGING}/Applications"

hdiutil create -volname "LiveScript" -srcfolder "${DMG_STAGING}" -ov -format UDZO "LiveScript.dmg"
rm -rf "${DMG_STAGING}"

echo "✅ Created: LiveScript.dmg"

# 3. Copy download packages to ~/Downloads and ~/Documents
DOWNLOADS_DIR="${HOME}/Downloads"
if [ -d "${DOWNLOADS_DIR}" ]; then
    echo "💾 Copying packages to ${DOWNLOADS_DIR}..."
    cp "LiveScript.dmg" "${DOWNLOADS_DIR}/LiveScript.dmg"
    cp "LiveScript.zip" "${DOWNLOADS_DIR}/LiveScript.zip"
    echo "✅ Saved download files to: ${DOWNLOADS_DIR}/LiveScript.dmg and .zip"
fi

DOCUMENTS_DIR="${HOME}/Documents"
if [ -d "${DOCUMENTS_DIR}" ]; then
    echo "💾 Copying packages to ${DOCUMENTS_DIR}..."
    cp "LiveScript.dmg" "${DOCUMENTS_DIR}/LiveScript.dmg"
    cp "LiveScript.zip" "${DOCUMENTS_DIR}/LiveScript.zip"
    echo "✅ Saved packages to: ${DOCUMENTS_DIR}/LiveScript.dmg and .zip"
fi

# 4. Install LiveScript.app into /Applications
echo "📲 Installing LiveScript.app into /Applications..."
rm -rf "/Applications/DynamicNotchAudio.app"
rm -rf "/Applications/LiveScript.app"
cp -R "${APP_DIR}" "/Applications/LiveScript.app"
echo "✅ Installed LiveScript.app to /Applications/LiveScript.app"

echo "🎉 Packaging and installation complete!"
