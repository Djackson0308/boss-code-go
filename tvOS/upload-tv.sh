#!/bin/bash
set -euo pipefail
umask 077
bundle=com.bosscodemedia.gotv
for item in APP_STORE_CONNECT_PRIVATE_KEY APP_STORE_CONNECT_KEY_IDENTIFIER APP_STORE_CONNECT_ISSUER_ID CERTIFICATE_PRIVATE_KEY; do
  if [[ -z "${!item:-}" ]]; then echo "Missing signing configuration: $item"; exit 1; fi
done
tmp=$(mktemp -d "$RUNNER_TEMP/gotv.XXXXXX")
kc="$tmp/sign.keychain-db"
trap 'security delete-keychain "$kc" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
keychain initialize --path "$kc" > "$tmp/init.log" 2>&1
echo "Checking distribution certificate and tvOS profile"
app-store-connect fetch-signing-files "$bundle" --platform IOS --type TVOS_APP_STORE --strict-match-identifier --create --certificates-dir "$tmp/certs" --profiles-dir "$tmp/profiles" > "$tmp/sign.log" 2>&1 || { echo "Unable to provision the TV app. Check API permissions and distribution certificate availability."; exit 1; }
keychain add-certificates --path "$kc" --certificate "$tmp/certs/*.p12" > "$tmp/import.log" 2>&1
unset CERTIFICATE_PRIVATE_KEY
for profile in "$tmp"/profiles/*.mobileprovision; do
  security cms -D -i "$profile" > "$tmp/profile.plist"
  plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$tmp/profile.plist"; }
  team=$(plist TeamIdentifier:0)
  [[ "$(plist Entitlements:application-identifier)" == "$team.$bundle" ]] || exit 1
  uuid=$(plist UUID)
  dest="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  mkdir -p "$dest"
  cp "$profile" "$dest/$uuid.mobileprovision"
  break
done
echo 'Archiving signed tvOS app'
xcodebuild -project GoTV.xcodeproj -scheme GoTV -configuration Release -destination 'generic/platform=tvOS' -archivePath "$tmp/TV.xcarchive" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$team" CODE_SIGN_IDENTITY="Apple Distribution" PROVISIONING_PROFILE="$uuid" archive > "$tmp/build.log" 2>&1 || { grep 'error:' "$tmp/build.log" | head -5; exit 1; }
app="$tmp/TV.xcarchive/Products/Applications/GoTV.app"
codesign --verify --strict "$app"
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = "$bundle"
test "$(plutil -extract CFBundleSupportedPlatforms.0 raw "$app/Info.plist")" = "AppleTVOS"
python3 - "$tmp/options.plist" "$bundle" "$uuid" "$team" <<'PY'
import plistlib,sys
_,path,bundle,profile,team=sys.argv
with open(path,'wb') as out:
    plistlib.dump(dict(method="app-store-connect",destination="export",teamID=team,signingStyle="manual",signingCertificate="Apple Distribution",provisioningProfiles={bundle:profile},manageAppVersionAndBuildNumber=False),out)
PY
echo "Exporting TV build"
xcodebuild -exportArchive -archivePath "$tmp/TV.xcarchive" -exportOptionsPlist "$tmp/options.plist" -exportPath "$tmp/out" > "$tmp/export.log" 2>&1 || { grep 'error:' "$tmp/export.log" | head -5; exit 1; }
echo "Uploading to App Store Connect only"
app-store-connect publish --path "$tmp/out/"*.ipa > "$tmp/upload.log" 2>&1 || { grep -Eo '(ITMS-[0-9]+|[0-9]{3} Unauthorized|[0-9]{3} Forbidden)' "$tmp/upload.log" | sort -u || true; exit 1; }
echo "Apple upload complete. Check TestFlight processing."
