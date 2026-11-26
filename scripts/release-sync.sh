#!/bin/zsh
set -eu
cd "${0:A:h:h}"
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
project="GymCountSync.xcodeproj/project.pbxproj"
release_version="${GYMCOUNT_RELEASE_VERSION:-$(awk -F ' = |;' '/MARKETING_VERSION = / { print $2; exit }' "$project")}"
release_build="${GYMCOUNT_RELEASE_BUILD:-$(awk -F ' = |;' '/CURRENT_PROJECT_VERSION = / { print $2; exit }' "$project")}"
release_dir="$PWD/build/TestFlight-$release_version-$release_build"
mkdir -p "$release_dir"
case "${1:-archive}" in
  archive|archive-internal)
    scheme='GymCount Capture'
    if [[ "${1:-archive}" == archive-internal ]]; then scheme='GymCount Internal TestFlight'; fi
    rtk proxy xcodebuild archive -project GymCountSync.xcodeproj -scheme "$scheme" \
      -destination 'generic/platform=iOS' \
      -archivePath "$release_dir/GymCount.xcarchive" -allowProvisioningUpdates \
      > "$release_dir/archive.log" 2>&1
    ;;
  export)
    if /usr/libexec/PlistBuddy -c 'Print :NSCameraUsageDescription' \
      "$release_dir/GymCount.xcarchive/Products/Applications/GymCount.app/Info.plist" >/dev/null 2>&1; then
      if [[ "$(/usr/libexec/PlistBuddy -c 'Print :testFlightInternalTestingOnly' "$release_dir/ExportOptions.plist")" != true ]]; then
        print -u2 'Capture-enabled archives require testFlightInternalTestingOnly=true.'
        exit 2
      fi
    fi
    rtk proxy xcodebuild -exportArchive -archivePath "$release_dir/GymCount.xcarchive" \
      -exportPath "$release_dir/export" -exportOptionsPlist "$release_dir/ExportOptions.plist" \
      -allowProvisioningUpdates > "$release_dir/export.log" 2>&1
    ;;
  upload)
    source "$HOME/.appstoreconnect/assettimemachine.env"
    rtk proxy xcrun altool --upload-app --type ios --file "$release_dir/export/GymCount.ipa" \
      --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" > "$release_dir/upload.log" 2>&1
    ;;
  status)
    source "$HOME/.appstoreconnect/assettimemachine.env"
    rtk proxy xcrun altool --build-status --delivery-id "$2" \
      --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
    ;;
  *) exit 2 ;;
esac
