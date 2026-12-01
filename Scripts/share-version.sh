#!/bin/sh
set -eu

# Read the app target's Identity values before processing or signing the extension.
project_file="$SRCROOT/trimiOS.xcodeproj/project.xcproj"
target_index=0
while :; do
	name=$(/usr/bin/plutil -extract "targets.$target_index.name" raw "$project_file")
	if [ "$name" = "trimiOS" ]; then break; fi
	target_index=$((target_index + 1))
done

read_version() {
	key="$1"
	value=$(/usr/bin/plutil -extract "targets.$target_index.build-settings.$key[config=$CONFIGURATION]" raw "$project_file" 2>/dev/null) ||
		value=$(/usr/bin/plutil -extract "targets.$target_index.build-settings.$key" raw "$project_file" 2>/dev/null) ||
		value=$(/usr/bin/plutil -extract "build-settings.$key" raw "$project_file")
	case "$value" in
		''|*[!0-9.]*) echo "error: Set a numeric $key in the Trimatillo app Identity fields." >&2; exit 1 ;;
	esac
	printf '%s' "$value"
}

version=$(read_version MARKETING_VERSION)
build=$(read_version CURRENT_PROJECT_VERSION)
output="$SCRIPT_OUTPUT_FILE_0"
/bin/cp "$SRCROOT/TrimatoShare/Info.plist" "$output"
/usr/bin/plutil -insert CFBundleShortVersionString -string "$version" "$output"
/usr/bin/plutil -insert CFBundleVersion -string "$build" "$output"
/usr/bin/plutil -insert CFBundleExecutable -string "$EXECUTABLE_NAME" "$output"
/usr/bin/plutil -insert CFBundleIdentifier -string "$PRODUCT_BUNDLE_IDENTIFIER" "$output"
/usr/bin/plutil -insert CFBundleName -string "$PRODUCT_NAME" "$output"
/usr/bin/plutil -insert CFBundlePackageType -string XPC! "$output"
/usr/bin/plutil -insert CFBundleInfoDictionaryVersion -string 6.0 "$output"
echo "Share extension version $version ($build) matches app Identity."
