#!/usr/bin/env bash
# Builds the .ipa – always unsigned (D-030): a signed .ipa would carry the Apple ID (e-mail) of the developer
# certificate. SideStore, AltStore, StikStore or Sideloadly sign it with the installing user's Apple ID; to run the
# app on your own device without them, build and run it from Xcode.
#   scripts/build-ipa.sh                                → build/ipa/StudyHelper.ipa, shown as development build
#   scripts/build-ipa.sh --channel=alpha.2 --build=17   → stage and build number of a release (scripts/release.sh,
#                                                         D-053): the app shows "0.0.3-alpha.2 (Build 17)";
#                                                         --channel=final for the final release
source "$(dirname "$0")/common.sh"

CHANNEL=dev
BUILD=""
for arg in "$@"; do
    case "$arg" in
        --channel=*) CHANNEL="${arg#--channel=}" ;;
        --build=*) BUILD="${arg#--build=}" ;;
        --unsigned) ;;   # accepted for older calls; the .ipa is unsigned anyway (D-030)
        *) fail "Unbekannte Option: $arg (erlaubt: --channel=STUFE.N|final, --build=N)" ;;
    esac
done
[[ "$CHANNEL" =~ ^(dev|final|(nightly|alpha|beta|rc)\.[1-9][0-9]*)$ ]] || fail "Ungültiger Kanal: $CHANNEL"
[[ -z "$BUILD" || "$BUILD" =~ ^[1-9][0-9]*$ ]] || fail "Ungültige Build-Nummer: $BUILD"
EXTRA=()
[[ -n "$BUILD" ]] && EXTRA+=(CURRENT_PROJECT_VERSION="$BUILD")

generate_project
ARCHIVE="$ROOT/build/StudyHelper.xcarchive"
OUT="$ROOT/build/ipa"
rm -rf "$ARCHIVE" "$OUT"
mkdir -p "$OUT"

step "Archiv bauen (Release, unsigniert, Kanal $CHANNEL${BUILD:+, Build $BUILD})"
xcodebuild archive -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -destination "generic/platform=iOS" -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" STUDYHELPER_CHANNEL="$CHANNEL" \
    ${EXTRA[@]+"${EXTRA[@]}"} -quiet

step ".ipa packen (unsigniert)"
APP="$ARCHIVE/Products/Applications/StudyHelper.app"
[[ -d "$APP" ]] || fail "App fehlt im Archiv: $APP"
STAGE="$OUT/stage"
mkdir -p "$STAGE/Payload"
ditto "$APP" "$STAGE/Payload/StudyHelper.app"
(cd "$STAGE" && zip -qry "$OUT/StudyHelper.ipa" Payload)
rm -rf "$STAGE"
IPA="$OUT/StudyHelper.ipa"
echo "Fertig: $IPA ($(du -h "$IPA" | cut -f1), unsigniert)"
