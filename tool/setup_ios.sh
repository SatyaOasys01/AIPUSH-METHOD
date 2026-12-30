#!/bin/bash
# Creates the iPhone project with Flutter's own template and adds the app's name, icon and permission texts.
# Runs on a Mac (or the cloud Mac in GitHub Actions). Safe to run again.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -d ios/Runner.xcodeproj ] || flutter create --platforms=ios --org com.aibtms --project-name btms_mobile .

put() { # key, type, value
  /usr/libexec/PlistBuddy -c "Delete :$1" ios/Runner/Info.plist 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$1 $2 $3" ios/Runner/Info.plist
}
put CFBundleDisplayName string "BTMS Tenders"
put NSLocalNetworkUsageDescription string "BTMS Tenders connects to the AI-BTMS computer on your office Wi-Fi."
put NSPhotoLibraryAddUsageDescription string "Lets you save a certificate image from the share sheet to Photos."
put ITSAppUsesNonExemptEncryption bool false

cp assets/icon/icon-1024.png ios/Runner/Assets.xcassets/AppIcon.appiconset/icon-1024.png
cat > ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json <<'JSON'
{"images":[{"filename":"icon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}
JSON
echo "The iPhone project is ready."
