# Shared helpers for the StudyHelper scripts. Source, don't execute.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_DIR="$ROOT/Packages/StudyHelperCore"
PROJECT="$ROOT/StudyHelper.xcodeproj"
SCHEME="StudyHelper"
SIM_DEVICE="${SIM_DEVICE:-iPhone 17}"
DERIVED_DATA="${DERIVED_DATA:-$ROOT/build/DerivedData}"

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
# Everything that ends up in the .ipa besides project.yml: the app, the package libraries it links and the scripts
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

# True if what goes into the .ipa differs between commit $1 and $2 (default HEAD): the release scripts decide with
# this whether a commit changed the app (nightly) and whether a final release still matches its RC (D-053).
ipa_changed_between() {
    ! git -C "$ROOT" diff --quiet "$1" "${2:-HEAD}" -- "${IPA_PATHS[@]}" project.yml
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
