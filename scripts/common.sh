# Shared helpers for the StudyHelper scripts. Source, don't execute.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_DIR="$ROOT/Packages/StudyHelperCore"
PROJECT="$ROOT/StudyHelper.xcodeproj"
SCHEME="StudyHelper"
SIM_DEVICE="${SIM_DEVICE:-iPhone 17}"
DERIVED_DATA="${DERIVED_DATA:-$ROOT/build/DerivedData}"

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
# Everything that ends up in the .ipa: the app, the package libraries it links, the build settings and the scripts
# that build it. Tests, docs, other scripts and the remaining package targets are not part of the app.
IPA_PATHS=(
    StudyHelper
    Packages/StudyHelperCore/Package.swift
    Packages/StudyHelperCore/Sources/StudyCore
    Packages/StudyHelperCore/Sources/StudyImport
    Packages/StudyHelperCore/Sources/StudyData
    Packages/StudyHelperCore/Sources/StudyAI
    scripts/build-ipa.sh
    scripts/embed-commit.sh
)

# True if the working tree or index changes anything that goes into the .ipa (D-039): project.yml counts only
# without its version lines. Docs, tests and other scripts do not.
app_changes_pending() {
    [[ -n "$(git -C "$ROOT" status --porcelain -- "${IPA_PATHS[@]}")" ]] && return 0
    git -C "$ROOT" diff HEAD -- project.yml | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' \
        | grep -qvE '^[+-]    (MARKETING_VERSION|CURRENT_PROJECT_VERSION):'
}

fail() { printf '\033[31mFehler: %s\033[0m\n' "$*" >&2; exit 1; }

require_xcodegen() {
    command -v xcodegen >/dev/null 2>&1 || fail "xcodegen nicht gefunden. Siehe docs/DECISIONS.md (XcodeGen-Installation)."
}

generate_project() {
    require_xcodegen
    step "Xcode-Projekt mit XcodeGen erzeugen"
    (cd "$ROOT" && xcodegen generate --quiet)
}

# --- Release notes in the structure of the SideStore releases (build info, what's changed, full changelog) ---

# Newest version tag (vA.B.C.D) reachable from $1 (default HEAD); empty if there is none.
last_release_tag() {
    git -C "$ROOT" describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*.[0-9]*' "${1:-HEAD}" 2>/dev/null || true
}

# "## Build Info" block: build time, commit and version. $1 = commit, $2 = version A.B.C.D
release_build_info() {
    echo "## Build-Info"
    echo
    echo "Gebaut am (UTC): \`$(date -u '+%a %b %e %H:%M:%S %Y')\`"
    echo "Datum (UTC): \`$(date -u +%F)\`"
    echo "Commit: \`$1\`"
    echo "Version: \`$2\`"
}

# "#### What's Changed" bullet list: subjects of the commits $1..$2 without the automatic "Source:" commits and the
# trailer lines. $1 may be empty (then only the newest commit counts).
release_changes() {
    local from="$1" to="$2" range subjects
    if [[ -n "$from" ]]; then range="$from..$to"; else range="-1 $to"; fi
    subjects="$(git -C "$ROOT" log --no-merges --format=%s $range | grep -v '^Source: ' || true)"
    echo "#### Änderungen:"
    if [[ -n "$subjects" ]]; then
        echo "$subjects" | sed 's/^/- /'
    else
        echo "- Keine inhaltlichen Änderungen seit dem letzten Release."
    fi
}

# "#### Full Changelog" line: compare link from tag $1 to commit $2 on GitHub ($3 = repo).
release_full_changelog() {
    [[ -n "$1" ]] || return 0
    echo
    echo "#### Vollständiger Verlauf: [$1...${2:0:8}](https://github.com/$3/compare/$1...$2)"
}
