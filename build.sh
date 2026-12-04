#!/bin/zsh
# Build wow-span and code-sign it.
#
set -e
cd ${0:A:h}

swiftc -O -swift-version 5 -import-objc-header VirtualDisplay.h main.swift -o wow-span
swiftc -O unmirror.swift -o unmirror

# A STABLE designated requirement, so the macOS permission grants survive a rebuild.
#
# macOS keys Screen Recording and Accessibility to the code's designated requirement. An ad-hoc
# signature's default requirement is "cdhash H<hash of this exact binary>", so rebuilding changes
# it and macOS treats the helper as a different app: the old entry still shows as enabled, but the
# new binary is rejected and the user has to add the app to the privacy lists again.
#
# Two ways to get a stable requirement:
#
#   1. A real signing certificate (Apple Development / Developer ID Application). Preferred, and
#      what a normal Mac developer would use.
#   2. An ad-hoc signature with an explicit designated requirement of just the bundle identifier.
#      Identical in every build, so the grant keeps applying. It identifies the app by name rather
#      than by signer, so it is weaker - but for a local helper that the user grants screen
#      recording to anyway, it is the difference between granting once and granting on every
#      rebuild.
#
# Option 2 needs no certificate, no keychain and no password, so it is the default here.
identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -oE '"(Apple Development|Developer ID Application)[^"]*"' | tr -d '"' || true)

# The bundle is the only thing we ship: one binary, one bundle id, one TCC identity.
bundle=WowSpan.app
rm -rf "$bundle"
mkdir -p "$bundle/Contents/MacOS"
cp wow-span "$bundle/Contents/MacOS/wow-span"
cat > "$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDisplayName</key><string>WowSpan</string>
  <key>CFBundleExecutable</key><string>wow-span</string>
  <key>CFBundleIdentifier</key><string>com.scottlandes.wow-span</string>
  <key>CFBundleName</key><string>WowSpan</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.3.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

bundle_id=com.scottlandes.wow-span
dr="=designated => identifier \"$bundle_id\""
if [[ -z $identity ]]; then
  codesign -f -s - --requirements "$dr" -i "$bundle_id" --timestamp=none "$bundle"
else
  codesign -f -s "$identity" -i "$bundle_id" --timestamp=none "$bundle"
fi
codesign --verify --strict "$bundle"

# The requirement is what macOS stores with the permission grant - print it, so it is visible that
# it is stable across rebuilds rather than a cdhash.
echo "build.sh: designated requirement: $(codesign -d -r- "$bundle" 2>&1 | grep -i designated | sed 's/.*designated => //')"

# The bare binary is a second TCC identity; drop it so there is only one app to grant.
rm -f wow-span

./WowSpan.app/Contents/MacOS/wow-span --selftest
