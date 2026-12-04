#!/bin/sh
# Build ichain.app (bundle + embedded profile; a bare CLI claiming these entitlements is SIGKILLed),
# install it to ~/Applications and link the binary as ~/.local/bin/ichain.
# Run `uv run provision.py` first (and again on each new Mac).
# Team and bundle id come from the profile; SIGN_IDENTITY from the environment or ./local.env.
set -eu
cd "$(dirname "$0")"
[ -f local.env ] && . ./local.env
IDENTITY=${IDENTITY:-${SIGN_IDENTITY:?set SIGN_IDENTITY (see local.env.example)}}  # release.sh sets IDENTITY
PROFILE=${PROFILE:-embedded.provisionprofile}  # release.sh passes the Developer ID one
VERSION=${VERSION:-0.0.0}
[ -f "$PROFILE" ] || { echo "no $PROFILE: run provision.py" >&2; exit 1; }
mkdir -p build
security cms -D -i "$PROFILE" > build/profile.plist
TEAM=$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' build/profile.plist)
APPID=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' build/profile.plist)
ID=${APPID#"$TEAM."}
APP=build/ichain.app

rm -rf build && mkdir -p "$APP/Contents/MacOS"
swiftc -O main.swift -o "$APP/Contents/MacOS/ichain"
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
mkdir -p "$APP/Contents/Resources" build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) assets/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>ichain</string>
  <key>CFBundleExecutable</key><string>ichain</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
cat > build/ent.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.application-identifier</key><string>$TEAM.$ID</string>
  <key>com.apple.developer.team-identifier</key><string>$TEAM</string>
  <key>keychain-access-groups</key><array><string>$TEAM.$ID</string></array>
</dict></plist>
EOF
codesign -f -s "$IDENTITY" -o runtime --timestamp --entitlements build/ent.plist "$APP"
[ "${NO_INSTALL:-}" = 1 ] && exit 0

mkdir -p ~/Applications ~/.local/bin
rm -rf ~/Applications/ichain.app && cp -R "$APP" ~/Applications/
ln -sf ~/Applications/ichain.app/Contents/MacOS/ichain ~/.local/bin/ichain
echo "installed: ~/.local/bin/ichain -> ~/Applications/ichain.app"
