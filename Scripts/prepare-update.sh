#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
APP_PATH="${PROJECT_DIR}/build/Screen Savor.app"
UPDATE_DIR="${PROJECT_DIR}/build/updates"
: "${SPARKLE_TOOLS_DIR:?Set SPARKLE_TOOLS_DIR to the bin directory of the Sparkle 2.10.1 distribution}"

[[ -d "${APP_PATH}" ]] || { echo "Build and notarize the app before preparing an update." >&2; exit 1; }
codesign --verify --deep --strict "${APP_PATH}"
PUBLIC_KEY="$("${SPARKLE_TOOLS_DIR}/generate_keys" --account io.github.dejavuscreensaver.DejaVuScreensaver -p)"
APP_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "${APP_PATH}/Contents/Info.plist")"
[[ "${PUBLIC_KEY}" == "${APP_KEY}" ]] || { echo "The Sparkle signing key does not match this app." >&2; exit 1; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP_PATH}/Contents/Info.plist")"
mkdir -p "${UPDATE_DIR}"
ditto -c -k --sequesterRsrc --keepParent "${APP_PATH}" "${UPDATE_DIR}/ScreenSavor-${VERSION}.zip"
# Generate only this release: a shared directory would rewrite older download URLs.
APPCAST_DIR="$(mktemp -d "${UPDATE_DIR}/.appcast.XXXXXX")"
trap 'rm -rf "${APPCAST_DIR}"' EXIT
cp "${UPDATE_DIR}/ScreenSavor-${VERSION}.zip" "${APPCAST_DIR}/"
"${SPARKLE_TOOLS_DIR}/generate_appcast" \
  --account io.github.dejavuscreensaver.DejaVuScreensaver \
  --download-url-prefix "https://github.com/DejaVuScreensaver/DejaVuScreensaver/releases/download/v${VERSION}/" \
  --link "https://github.com/DejaVuScreensaver/DejaVuScreensaver/releases" \
  --maximum-deltas 0 \
  "${APPCAST_DIR}"

python3 - "${PROJECT_DIR}/appcast.xml" "${APPCAST_DIR}/appcast.xml" "${UPDATE_DIR}/appcast.xml" "${VERSION}" <<'PY'
import copy
import sys
import xml.etree.ElementTree as ET

namespace = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", namespace)
original, generated, destination, version = sys.argv[1:]
tree = ET.parse(original)
channel = tree.find("channel")
items = ET.parse(generated).findall("channel/item")
assert len(items) == 1, "Expected one generated release"
item = items[0]
assert item.findtext(f"{{{namespace}}}shortVersionString") == version
assert f"/v{version}/ScreenSavor-{version}.zip" in item.find("enclosure").get("url", "")
old_items = [copy.deepcopy(entry) for entry in channel.findall("item")
             if entry.findtext(f"{{{namespace}}}shortVersionString") != version]
for entry in list(channel.findall("item")):
    channel.remove(entry)
channel.append(item)
channel.extend(old_items)
tree.write(destination, encoding="utf-8", xml_declaration=True)
merged = ET.parse(destination).findall("channel/item")
assert [ET.tostring(entry) for entry in merged[1:]] == [ET.tostring(entry) for entry in old_items], "Historical releases changed"
PY

echo "Upload ${UPDATE_DIR}/ScreenSavor-${VERSION}.zip to GitHub release v${VERSION}."
echo "Then copy ${UPDATE_DIR}/appcast.xml to the repository root and publish it on main."
