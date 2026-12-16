#!/bin/bash
# Build MediaTrace for iOS and pack an IPA on macOS.
#
# Usage:
#   ./scripts/build-ipa.sh unsigned
#       No Apple account needed. Produces an unsigned IPA that must be signed
#       with Sideloadly / AltStore / SideStore / TrollStore before installing.
#
#   TEAM_ID=ABCDE12345 BUNDLE_ID=com.example.mediatrace ./scripts/build-ipa.sh signed
#       Uses Xcode automatic signing (requires the Apple ID / certificate to be
#       signed in under Xcode > Settings > Accounts) and exports a development IPA.
#
# Needs: macOS + Xcode (full app, not just Command Line Tools) + Node.js.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="${ROOT_DIR}/safari-project/MediaTrace/MediaTrace.xcodeproj"
SCHEME="MediaTrace (iOS)"
MODE="${1:-unsigned}"

cd "${ROOT_DIR}"

command -v xcodebuild >/dev/null 2>&1 || { echo "Error: xcodebuild not found. Run this on macOS with Xcode installed." >&2; exit 1; }
command -v node >/dev/null 2>&1 || { echo "Error: Node.js is required by scripts/build-safari.sh." >&2; exit 1; }

VERSION="$(tr -d ' \r\n' < VERSION)"
OUT_DIR="${ROOT_DIR}/dist"
mkdir -p "${OUT_DIR}"

echo "==> Syncing Safari extension resources"
chmod +x "${ROOT_DIR}/scripts/build-safari.sh"
"${ROOT_DIR}/scripts/build-safari.sh"

if [ "${MODE}" = "unsigned" ]; then
  echo "==> Building unsigned iOS app (${SCHEME})"
  rm -rf "${ROOT_DIR}/build"
  xcodebuild \
    -project "${PROJECT}" \
    -target "${SCHEME}" \
    -configuration Release \
    -sdk iphoneos \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    DEVELOPMENT_TEAM="" \
    SYMROOT="${ROOT_DIR}/build" \
    OBJROOT="${ROOT_DIR}/build/obj" \
    build

  APP="${ROOT_DIR}/build/Release-iphoneos/MediaTrace.app"
  test -d "${APP}/PlugIns/MediaTrace Extension.appex"

  rm -rf "${ROOT_DIR}/build/Payload"
  mkdir -p "${ROOT_DIR}/build/Payload"
  cp -R "${APP}" "${ROOT_DIR}/build/Payload/"
  IPA="${OUT_DIR}/MediaTrace-${VERSION}-ios-unsigned.ipa"
  rm -f "${IPA}"
  ( cd "${ROOT_DIR}/build" && zip -qry "${IPA}" Payload )

elif [ "${MODE}" = "signed" ]; then
  if [ -z "${TEAM_ID:-}" ]; then
    echo "Error: TEAM_ID is required, e.g. TEAM_ID=ABCDE12345 BUNDLE_ID=com.example.mediatrace $0 signed" >&2
    exit 1
  fi
  BUNDLE_ID="${BUNDLE_ID:-com.example.mediatrace}"

  echo "==> Configuring Apple signing (Team ${TEAM_ID}, Bundle ${BUNDLE_ID})"
  MEDIATRACE_APPLE_BASE_ID="${BUNDLE_ID}" \
  MEDIATRACE_APPLE_TEAM_ID="${TEAM_ID}" \
    "${ROOT_DIR}/scripts/configure-apple-signing.sh"

  echo "==> Archiving"
  rm -rf "${ROOT_DIR}/build"
  xcodebuild archive \
    -project "${PROJECT}" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "${ROOT_DIR}/build/MediaTrace.xcarchive" \
    -allowProvisioningUpdates

  echo "==> Exporting IPA (development)"
  EXPORT_DIR="${ROOT_DIR}/build/export"
  mkdir -p "${EXPORT_DIR}"
  cat > "${ROOT_DIR}/build/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>development</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>compileBitcode</key>
	<false/>
	<key>stripSwiftSymbols</key>
	<true/>
	<key>destination</key>
	<string>export</string>
</dict>
</plist>
EOF

  xcodebuild -exportArchive \
    -archivePath "${ROOT_DIR}/build/MediaTrace.xcarchive" \
    -exportOptionsPlist "${ROOT_DIR}/build/ExportOptions.plist" \
    -exportPath "${EXPORT_DIR}" \
    -allowProvisioningUpdates

  IPA="${OUT_DIR}/MediaTrace-${VERSION}-ios-signed.ipa"
  rm -f "${IPA}"
  cp "${EXPORT_DIR}"/*.ipa "${IPA}" 2>/dev/null || {
    echo "Export finished but no .ipa was produced. Open the project in Xcode and use Product > Archive > Distribute App > Development." >&2
    exit 1
  }

else
  echo "Usage: $0 [unsigned|signed]" >&2
  exit 2
fi

echo "==> Done: ${IPA}"
