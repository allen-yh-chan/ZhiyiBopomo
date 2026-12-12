#!/bin/bash
# Package the sandboxed, non-IMK trial with exactly the resources built for this local IME.
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(swift build -c release --package-path macos --force-resolved-versions --show-bin-path)
src=build/知意注音.app/Contents/Resources
dest=build/知意注音試打.app
id=org.zhiyibopomo.trial
stage=$(mktemp -d build/.trial-XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/知意注音試打.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/ZhiyiBopomoTrial" "$app/Contents/MacOS/ZhiyiBopomoTrial"
# Do not inherit the IME's InfoPlist.strings, input mode or update helper.
for item in "$src"/*; do
  case "$item" in *.lproj) continue ;; esac
  cp -cR "$item" "$app/Contents/Resources/"
done
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleExecutable</key><string>ZhiyiBopomoTrial</string>
  <key>CFBundleName</key><string>知意注音試打</string>
  <key>CFBundleDisplayName</key><string>知意注音試打</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSHasLocalizedDisplayName</key><true/>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon.icns</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
for lang in en zh-Hant; do
  name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$src/$lang.lproj/InfoPlist.strings")
  if [ "$lang" = en ]; then name="$name Trial"; else name="${name}試打"; fi
  mkdir -p "$app/Contents/Resources/$lang.lproj"
  printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$name" "$name" > "$app/Contents/Resources/$lang.lproj/InfoPlist.strings"
done
cat >"$stage/sandbox.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>
PLIST
codesign --force --sign - --entitlements "$stage/sandbox.plist" "$app"
codesign --verify --strict --deep "$app"
if [ -e "$dest" ]; then
  [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dest/Contents/Info.plist")" = "$id" ]
  mv "$dest" "$stage/old.app"
fi
if ! mv "$app" "$dest"; then
  if [ -d "$stage/old.app" ]; then mv "$stage/old.app" "$dest"; fi
  exit 1
fi
