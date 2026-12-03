#!/bin/zsh
set -eu
# Usage: zsh Prototypes/Menus/run.sh BOOTED_SIMULATOR_UUID
# Compiles production components into a separate disposable test app.
root="$(cd "$(dirname "$0")/../.." && pwd)"
output="$(mktemp -d /private/tmp/trimatillo-menu-check.XXXXXX)"
app="$output/MenuCheck.app"
mkdir -p "$app"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 5 -target arm64-apple-ios27.2-simulator -sdk "$sdk" \
  "$root/trimiOS/EditorTheme.swift" "$root/trimiOS/EditorMenuAction.swift" \
  "$root/trimiOS/EditorMenuControl.swift" "$root/trimiOS/EditorMenuButton.swift" \
  "$root/trimiOS/EditorSelectionMenu.swift" "$root/Prototypes/Menus/Check.swift" \
  -o "$app/MenuCheck"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MenuCheck</string>
<key>CFBundleIdentifier</key><string>com.marconius.trimatillo.menu-check-v2</string>
<key>CFBundleName</key><string>MenuCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
</dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl install "$1" "$app"
SIMCTL_CHILD_MENU_CHECK_RUN_ID="$output" xcrun simctl launch --terminate-running-process "$1" com.marconius.trimatillo.menu-check-v2
container="$(xcrun simctl get_app_container "$1" com.marconius.trimatillo.menu-check-v2 data)"
for attempt in {1..30}; do
  if [[ -f "$container/Documents/result.txt" ]] && [[ "$(head -n 1 "$container/Documents/result.txt")" == "$output" ]]; then
    cat "$container/Documents/result.txt"
    rg -q '^PASS:' "$container/Documents/result.txt"
    exit $?
  fi
  sleep 1
done
print -u2 'Timed out waiting for menu checks'
exit 1
