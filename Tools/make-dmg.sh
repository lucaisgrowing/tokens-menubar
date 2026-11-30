#!/bin/bash
# Packages TokensBar.app into a styled macOS drag-to-Applications DMG installer.
#
#   ./Tools/make-dmg.sh                          # TokensBar.app -> TokensBar.dmg
#   ./Tools/make-dmg.sh path/to/App.app out.dmg  # custom paths
#
# Uses only macOS built-in tools (hdiutil, swift, tiffutil, osascript, ditto).
set -euo pipefail

DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$DIR/TokensBar.app}"
OUT="${2:-$DIR/TokensBar.dmg}"
VOL_NAME="TokensBar"

if [[ ! -d "$APP" ]]; then
  echo "error: app bundle not found at $APP" >&2
  exit 1
fi

TMP="$(mktemp -d)"
MOUNT_DIR=""
cleanup() {
  if [[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

BG_TIFF="$TMP/bg.tiff"
swift "$DIR/Tools/make-dmg-bg.swift" "$BG_TIFF"

STAGE="$TMP/stage"
mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/TokensBar.app"
ln -s /Applications "$STAGE/Applications"
cp "$BG_TIFF" "$STAGE/.background/bg.tiff"

if [[ -f "$DIR/Resources/AppIcon.icns" ]]; then
  cp "$DIR/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"
fi

RW_DMG="$TMP/TokensBar-rw.dmg"
# Give generous headroom above the bundle size so Finder can write .DS_Store cleanly.
APP_KB="$(du -sk "$STAGE" | awk '{print $1}')"
SIZE_MB="$(( (APP_KB / 1024) + 24 ))"
[[ $SIZE_MB -lt 32 ]] && SIZE_MB=32

hdiutil create \
  -srcfolder "$STAGE" \
  -volname "$VOL_NAME" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -size "${SIZE_MB}m" \
  "$RW_DMG" >/dev/null

# Attach without opening a surprise Finder window yet; capture exact mount point.
ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_DIR="$(echo "$ATTACH_OUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
if [[ -z "$MOUNT_DIR" || ! -d "$MOUNT_DIR" ]]; then
  echo "error: failed to mount temporary DMG" >&2
  echo "$ATTACH_OUT" >&2
  exit 1
fi

# Mark the custom volume icon flag if available so the mounted disk shows TokensBar's icon.
if [[ -f "$MOUNT_DIR/.VolumeIcon.icns" ]]; then
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_DIR" >/dev/null 2>&1 || true
  elif xcrun -f SetFile >/dev/null 2>&1; then
    "$(xcrun -f SetFile)" -a C "$MOUNT_DIR" >/dev/null 2>&1 || true
  fi
fi

# Hide the .background folder and .VolumeIcon.icns in Finder.
chflags hidden "$MOUNT_DIR/.background" 2>/dev/null || true
[[ -f "$MOUNT_DIR/.VolumeIcon.icns" ]] && chflags hidden "$MOUNT_DIR/.VolumeIcon.icns" 2>/dev/null || true

# Apply Finder window geometry, HiDPI background picture, and exact icon coordinates.
# On headless environments without a Finder GUI session, warn rather than aborting.
VOL_BASENAME="$(basename "$MOUNT_DIR")"
if osascript <<EOF
tell application "Finder"
  tell disk "$VOL_BASENAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {180, 120, 840, 568}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 112
    set text size of viewOptions to 12
    set background picture of viewOptions to file ".background:bg.tiff"
    set position of item "TokensBar.app" of container window to {176, 214}
    set position of item "Applications" of container window to {484, 214}
    update without registering applications
    delay 1
    close
    open
    delay 1
    close
  end tell
end tell
EOF
then
  echo "styled Finder DMG window for /Volumes/$VOL_BASENAME"
else
  echo "warn: Finder AppleScript styling unavailable in this session; DMG still contains TokensBar.app + Applications symlink" >&2
fi

sync
sleep 1
hdiutil detach "$MOUNT_DIR" >/dev/null
MOUNT_DIR=""

rm -f "$OUT"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
hdiutil verify "$OUT" >/dev/null

BYTES="$(stat -f%z "$OUT")"
echo "packaged: $OUT ($BYTES bytes)"
