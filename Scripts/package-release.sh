#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
destination="${1:-dist/tiny}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
swift build --scratch-path .build/tiny -c release
bin="$(swift build --scratch-path .build/tiny -c release --show-bin-path)"

stage="$(mktemp -d "$destination/.kefan.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/KeFan.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$contents/Resources"
cp Resources/Info.plist "$contents/"
cp KeFan.icns LICENSE NOTICE.md "$contents/Resources/"
install -m 755 Resources/install-control.sh "$contents/Resources/install-control.sh"
install -m 755 "$bin/KeFan" "$contents/MacOS/KeFan"
install -m 755 "$bin/KeFanService" "$contents/Helpers/KeFanService"
strip -x "$contents/MacOS/KeFan" "$contents/Helpers/KeFanService"
plutil -lint "$contents/Info.plist"
bash -n "$contents/Resources/install-control.sh"
codesign --force --sign - "$contents/Helpers/KeFanService"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -e "$destination/KeFan.app" ]]; then mv "$destination/KeFan.app" "$stage/previous.app"; fi
if ! mv "$app" "$destination/KeFan.app"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$destination/KeFan.app"; fi
    exit 1
fi
printf '%s\n' "$destination/KeFan.app"
