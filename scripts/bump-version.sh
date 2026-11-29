#!/usr/bin/env bash
# App version MAJOR.MINOR.PATCH = MARKETING_VERSION in project.yml (D-053). Stage and running number live only in the
# release tag (scripts/release.sh), the build number is assigned when a release is built (CURRENT_PROJECT_VERSION in
# project.yml stays "0" for builds from Xcode).
#   scripts/bump-version.sh --show        prints the current version
#   scripts/bump-version.sh --set 0.0.4   new version (only after asking the developer); stage numbers start at 1 again
source "$(dirname "$0")/common.sh"
FILE="$ROOT/project.yml"
marketing="$(awk -F'"' '/^    MARKETING_VERSION:/{print $2; exit}' "$FILE")"
[[ "$marketing" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "MARKETING_VERSION in project.yml unlesbar: '$marketing'"

case "${1:-}" in
    --show) echo "$marketing" ;;
    --set)
        [[ "${2:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Aufruf: scripts/bump-version.sh --set A.B.C"
        sed -i '' -E "s/^(    MARKETING_VERSION: )\"[^\"]*\"/\1\"$2\"/" "$FILE"
        git -C "$ROOT" add project.yml
        echo "Version $2" ;;
    *) fail "Aufruf: scripts/bump-version.sh --show | --set A.B.C" ;;
esac
