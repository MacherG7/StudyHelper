#!/usr/bin/env bash
# Stage releases (CLAUDE.md "Release-Prozess", docs/DECISIONS.md D-053). Version MAJOR.MINOR.PATCH from project.yml;
# stage and running number (per version, from 1) only in the tag: v0.0.3-nightly.1, -alpha.N, -beta.N, -rc.N, and
# v0.0.3 for the final release.
#
#   scripts/release.sh nightly|alpha|beta|rc --notes=FILE [--dry-run]
#   scripts/release.sh final --notes=FILE --confirmed [--dry-run]   only after the developer's explicit OK
#   scripts/release.sh push TAG...                                   only after the developer's OK
#   scripts/release.sh discard TAG                                   drop a prepared, unpublished release
#
# Preparing a stage happens only locally: checks the precondition of the stage (nightly: the commit changes the app,
# the .ipa builds; alpha, beta, rc, final: scripts/test.sh --ui – a failing test stops before anything is tagged),
# builds the unsigned .ipa with the next build number, adds it to distribution/source.json (commit "Source: …"),
# tags the app commit and keeps .ipa and notes in build/release/<tag>/.
# `push` first pushes the tags and creates the GitHub releases with the .ipa (nightly, alpha, beta and rc as
# pre-releases, the final release as latest), then main with the source – so the source never points at a missing
# .ipa. It refuses when the unpushed source would also list a release that is not being pushed.
# Release notes (FILE): for users, short, German, sections „Neu“, „Geändert“, „Behoben“; the same text goes into
# the GitHub release and the source.
source "$(dirname "$0")/common.sh"
REPO="MacherG7/StudyHelper"
SOURCE="$ROOT/distribution/source.json"
UPDATE_SOURCE=(python3 "$ROOT/scripts/update-source.py")
RELEASES="$ROOT/build/release"

usage() {
    fail "Aufruf: scripts/release.sh nightly|alpha|beta|rc --notes=DATEI [--dry-run]
       scripts/release.sh final --notes=DATEI --confirmed [--dry-run]
       scripts/release.sh push TAG...
       scripts/release.sh discard TAG"
}

# Sets TITLE, ASSET, PRERELEASE and STAGE for tag $1 (fails on an invalid tag).
describe_tag() {
    local description
    description="$("${UPDATE_SOURCE[@]}" --describe "$1")" || fail "Ungültiger Tag: $1"
    eval "$description"
}

# Release tags that the unpushed source (HEAD) lists in addition to origin/main.
unpublished_source_tags() {
    local old
    old="$(mktemp "${TMPDIR:-/tmp}/studyhelper-source.XXXXXX")"
    git -C "$ROOT" show origin/main:distribution/source.json > "$old" 2>/dev/null || echo '{"apps": []}' > "$old"
    "${UPDATE_SOURCE[@]}" --new-tags "$old" "$SOURCE"
    rm -f "$old"
}

# --- push ---------------------------------------------------------------------------------------

push_releases() {
    [[ $# -ge 1 ]] || usage
    command -v gh >/dev/null 2>&1 || fail "gh fehlt (brew install gh, dann gh auth login)."
    "$ROOT/scripts/check-secrets.sh"
    git -C "$ROOT" fetch -q origin main || fail "origin/main nicht erreichbar."
    local tag listed extra=""
    for tag in "$@"; do
        git -C "$ROOT" rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "Tag $tag gibt es lokal nicht."
        describe_tag "$tag"
        [[ -f "$RELEASES/$tag/notes.md" && -f "$RELEASES/$tag/$ASSET" ]] \
            || fail "$RELEASES/$tag/ ist unvollständig – erst scripts/release.sh <stufe> vorbereiten."
        git -C "$ROOT" merge-base --is-ancestor "$tag" HEAD || fail "$tag liegt nicht auf dem aktuellen Branch."
    done
    for listed in $(unpublished_source_tags); do
        [[ " $* " == *" $listed "* ]] || extra+=" $listed"
    done
    [[ -z "$extra" ]] || fail "Die Source enthält auch noch nicht freigegebene Releases:$extra
       Mit freigeben (scripts/release.sh push … $extra) oder verwerfen (scripts/release.sh discard <tag>)."

    # Tags and releases first, the source last: the source must never list an .ipa that is not online yet.
    for tag in "$@"; do
        describe_tag "$tag"
        step "Release $tag auf GitHub"
        git -C "$ROOT" push -q origin "refs/tags/$tag"
        if gh release view "$tag" --repo "$REPO" >/dev/null 2>&1; then
            echo "Release $tag gibt es schon."
        elif [[ "$PRERELEASE" == 1 ]]; then
            gh release create "$tag" "$RELEASES/$tag/$ASSET" --repo "$REPO" --verify-tag --prerelease --latest=false \
                --title "$TITLE" --notes-file "$RELEASES/$tag/notes.md"
        else
            gh release create "$tag" "$RELEASES/$tag/$ASSET" --repo "$REPO" --verify-tag --latest \
                --title "$TITLE" --notes-file "$RELEASES/$tag/notes.md"
        fi
        gh release view "$tag" --repo "$REPO" --json assets --jq '.assets[].name' | grep -qxF "$ASSET" \
            || gh release upload "$tag" "$RELEASES/$tag/$ASSET" --repo "$REPO" \
            || fail "Die .ipa hängt nicht am Release $tag – Source nicht veröffentlicht. Erneut: scripts/release.sh push $*"
        echo "Veröffentlicht: https://github.com/$REPO/releases/tag/$tag"
    done

    "$ROOT/scripts/publish.sh" --with-source
    echo "Source-URL: https://raw.githubusercontent.com/$REPO/main/distribution/source.json"
}

# --- discard ------------------------------------------------------------------------------------

discard_release() {
    [[ $# -eq 1 ]] || usage
    local tag="$1" commit
    describe_tag "$tag"
    git -C "$ROOT" rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "Tag $tag gibt es lokal nicht."
    if git -C "$ROOT" ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
        fail "$tag ist schon auf GitHub – veröffentlichte Releases werden nicht verworfen."
    fi
    [[ -z "$(git -C "$ROOT" status --porcelain --untracked-files=no -- distribution/source.json)" ]] \
        || fail "distribution/source.json hat uncommittete Änderungen."
    step "$tag verwerfen"
    commit="$(git -C "$ROOT" rev-parse HEAD)"
    if [[ "$(git -C "$ROOT" log -1 --format=%s HEAD)" == "Source: $TITLE" ]] \
        && [[ "$(git -C "$ROOT" diff-tree --no-commit-id --name-only -r HEAD)" == "distribution/source.json" ]] \
        && ! git -C "$ROOT" merge-base --is-ancestor HEAD origin/main 2>/dev/null; then
        git -C "$ROOT" reset -q --keep HEAD~1
        echo "Lokalen Commit „Source: $TITLE“ (${commit:0:7}) entfernt."
    else
        "${UPDATE_SOURCE[@]}" --remove-tag "$tag" --source "$SOURCE"
        "${UPDATE_SOURCE[@]}" --check "$SOURCE"
        if ! git -C "$ROOT" diff --quiet -- distribution/source.json; then
            git -C "$ROOT" add distribution/source.json
            git -C "$ROOT" commit -q -m "Source: $TITLE verworfen" -m "Vorbereitetes Release $tag aus distribution/source.json entfernt (D-053)." \
                -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
        fi
    fi
    git -C "$ROOT" tag -d "$tag" >/dev/null
    rm -rf "$RELEASES/$tag"
    echo "$tag verworfen (Tag, Source-Eintrag, build/release/$tag)."
}

[[ $# -ge 1 ]] || usage
case "$1" in
    push) shift; push_releases "$@"; exit 0 ;;
    discard) shift; discard_release "$@"; exit 0 ;;
esac

# --- prepare ------------------------------------------------------------------------------------

STAGE="$1"
shift
[[ "$STAGE" =~ ^(nightly|alpha|beta|rc|final)$ ]] || usage
NOTES=""
DRY=0
CONFIRMED=0
for arg in "$@"; do
    case "$arg" in
        --notes=*) NOTES="${arg#--notes=}" ;;
        --dry-run) DRY=1 ;;
        --confirmed) CONFIRMED=1 ;;
        *) usage ;;
    esac
done

[[ -n "$NOTES" && -f "$NOTES" ]] || fail "Release-Notes fehlen: --notes=DATEI (für Nutzer, „Neu“/„Geändert“/„Behoben“)."
grep -qE '^#+[[:space:]]*(Neu|Geändert|Behoben)[[:space:]]*$' "$NOTES" \
    || fail "Die Release-Notes brauchen mindestens einen Abschnitt „Neu“, „Geändert“ oder „Behoben“ (Überschrift)."
if [[ "$STAGE" == final && $CONFIRMED == 0 && $DRY == 0 ]]; then
    fail "Das finale Release gibt es nur nach ausdrücklichem OK des Entwicklers: --confirmed."
fi
[[ "$(git -C "$ROOT" rev-parse --abbrev-ref HEAD)" == main ]] || fail "Releases nur vom Branch main."
# Untracked files in app folders count too: XcodeGen and SwiftPM compile everything in them.
if [[ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" \
    || -n "$(git -C "$ROOT" status --porcelain -- "${IPA_PATHS[@]}" project.yml)" ]]; then
    [[ $DRY == 1 ]] || fail "Uncommittete Änderungen – die .ipa entspräche nicht dem Commit. Erst committen."
    echo "Hinweis: uncommittete Änderungen (bei einem echten Lauf ein Fehler)."
fi

git -C "$ROOT" fetch -q --tags origin 2>/dev/null || echo "Hinweis: Tags von GitHub nicht abrufbar, zähle nur lokale."
VERSION="$("$ROOT/scripts/bump-version.sh" --show)"

# Highest running number of a stage for this version (0 if none).
last_number() {
    git -C "$ROOT" tag -l "v$VERSION-$1.*" | sed -nE "s/^v$VERSION-$1\.([0-9]+)$/\1/p" | sort -n | tail -1
}
latest_tag() {
    local n
    n="$(last_number "$1")"
    if [[ -n "$n" ]]; then echo "v$VERSION-$1.$n"; fi
}

TARGET="$(git -C "$ROOT" rev-parse HEAD)"
case "$STAGE" in
    nightly)
        LAST="$(git -C "$ROOT" describe --tags --abbrev=0 --match 'v[0-9]*' HEAD 2>/dev/null || true)"
        if [[ -n "$LAST" ]] && ! ipa_changed_between "$LAST" HEAD; then
            fail "Seit $LAST keine Änderung am App-Code – keine Nightly."
        fi ;;
    beta)
        [[ -n "$(latest_tag alpha)" ]] || fail "Für $VERSION gibt es noch keine Alpha – eine Beta kommt nach den Alphas." ;;
    rc)
        BETA="$(latest_tag beta)"
        [[ -n "$BETA" ]] || fail "Für $VERSION gibt es noch keine Beta – ein RC kommt nach der Beta."
        step "Seit $BETA an der App geändert (nur Bugfixes erlaubt, keine neuen Funktionen)"
        git -C "$ROOT" log --oneline --no-merges "$BETA..HEAD" -- "${IPA_PATHS[@]}" project.yml ;;
    final)
        RC="$(latest_tag rc)"
        [[ -n "$RC" ]] || fail "Für $VERSION gibt es keinen RC – das finale Release kommt aus einem unveränderten RC."
        git -C "$ROOT" rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null && fail "v$VERSION gibt es schon."
        ipa_changed_between "$RC" HEAD && fail "Seit $RC hat sich die App geändert – erst ein neuer RC."
        TARGET="$(git -C "$ROOT" rev-parse "$RC^{commit}")" ;;
esac

if [[ "$STAGE" == final ]]; then
    TAG="v$VERSION"
    CHANNEL=final
else
    NUMBER=$(( $(last_number "$STAGE") + 1 ))
    TAG="v$VERSION-$STAGE.$NUMBER"
    CHANNEL="$STAGE.$NUMBER"
fi
git -C "$ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && fail "Tag $TAG gibt es schon."
describe_tag "$TAG"
BUILD="$("${UPDATE_SOURCE[@]}" --next-build "$SOURCE")"

if [[ $DRY == 1 ]]; then
    echo "$TITLE: Tag $TAG auf ${TARGET:0:7}, Build $BUILD, Kanal $CHANNEL, .ipa $ASSET,"\
        "$([[ $PRERELEASE == 1 ]] && echo Pre-release || echo "Release (latest)")"
    exit 0
fi

case "$STAGE" in
    nightly) ;;   # the .ipa build below is the check that the project builds
    *) step "Alle Tests mit UI-Tests ($STAGE)"; "$ROOT/scripts/test.sh" --ui || fail "Tests fehlgeschlagen – $TAG nicht getaggt." ;;
esac

DIR="$RELEASES/$TAG"
rm -rf "$DIR" && mkdir -p "$DIR"
cp "$NOTES" "$DIR/notes.md"
if [[ "$TARGET" == "$(git -C "$ROOT" rev-parse HEAD)" ]]; then
    "$ROOT/scripts/build-ipa.sh" --channel="$CHANNEL" --build="$BUILD"
    mv "$ROOT/build/ipa/StudyHelper.ipa" "$DIR/$ASSET"
else
    # The final release is built from the RC commit itself (the app shows its commit, D-029).
    TMP="$(mktemp -d "${TMPDIR:-/tmp}/studyhelper-release.XXXXXX")"
    trap 'git -C "$ROOT" worktree remove --force "$TMP" >/dev/null 2>&1 || true; rm -rf "$TMP"' EXIT
    git -C "$ROOT" worktree add -q --detach "$TMP" "$TARGET"
    "$TMP/scripts/build-ipa.sh" --channel="$CHANNEL" --build="$BUILD"
    mv "$TMP/build/ipa/StudyHelper.ipa" "$DIR/$ASSET"
fi

step "Source: $TITLE"
if ! "${UPDATE_SOURCE[@]}" --ipa "$DIR/$ASSET" --source "$SOURCE" --repo "$REPO" --tag "$TAG" \
        --notes-file "$DIR/notes.md" >/dev/null || ! "${UPDATE_SOURCE[@]}" --check "$SOURCE"; then
    git -C "$ROOT" checkout -- distribution/source.json
    fail "Source-Eintrag fehlgeschlagen – nichts getaggt."
fi
# Source commit first, tag last: an interrupted run leaves no tag without its source entry.
git -C "$ROOT" add distribution/source.json
git -C "$ROOT" commit -q -m "Source: $TITLE" -m "Release $TAG in distribution/source.json (D-053)." \
    -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git -C "$ROOT" tag -a "$TAG" "$TARGET" -m "$TITLE"

step "Lokal vorbereitet: $TAG (Build $BUILD)"
echo "Release-Notes:"
echo
cat "$DIR/notes.md"
echo
echo "Noch nichts veröffentlicht. Nach OK des Entwicklers: scripts/release.sh push $TAG"
echo "Verwerfen: scripts/release.sh discard $TAG"
