#!/usr/bin/env bash
# Pushes the current commits to GitHub (origin/main) after the secret check and brings the main checkout that Xcode
# opens up to date (fast-forward; its post-merge hook regenerates the project). No tags, no releases: those come
# from scripts/release.sh push after the developer's OK (D-053).
#   scripts/publish.sh                 refuses commits that change distribution/source.json
#   scripts/publish.sh --with-source   also those (only scripts/release.sh push, i.e. after the developer's OK)
source "$(dirname "$0")/common.sh"
WITH_SOURCE=0
for arg in "$@"; do
    case "$arg" in
        --with-source) WITH_SOURCE=1 ;;
        *) fail "Unbekannte Option: $arg (erlaubt: --with-source)" ;;
    esac
done

"$ROOT/scripts/check-secrets.sh"

git -C "$ROOT" fetch -q origin main || fail "origin/main nicht erreichbar."
git -C "$ROOT" merge-base --is-ancestor origin/main HEAD \
    || fail "origin/main hat Commits, die hier fehlen. Erst zusammenführen."
if [[ $WITH_SOURCE == 0 ]] && ! git -C "$ROOT" diff --quiet origin/main HEAD -- distribution/source.json; then
    fail "Die Commits ändern distribution/source.json. Die Source geht nur mit OK des Entwicklers raus:
       scripts/release.sh push <tag>"
fi

step "Nach GitHub pushen (origin/main)"
git -C "$ROOT" push origin HEAD:main

# The main checkout is the first entry of `git worktree list`.
MAIN_CHECKOUT="$(git -C "$ROOT" worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')"
step "Lokalen Checkout für Xcode aktualisieren: $MAIN_CHECKOUT"
if [[ "$(git -C "$MAIN_CHECKOUT" rev-parse --abbrev-ref HEAD)" != "main" ]]; then
    echo "Übersprungen: dort ist nicht der Branch main ausgecheckt."
elif [[ "$MAIN_CHECKOUT" == "$ROOT" ]]; then
    "$ROOT/scripts/bootstrap.sh"
elif git -C "$MAIN_CHECKOUT" merge --ff-only -q "$(git -C "$ROOT" rev-parse HEAD)"; then
    git -C "$MAIN_CHECKOUT" fetch -q origin || true
    echo "Aktualisiert auf $(git -C "$MAIN_CHECKOUT" log --oneline -1)"
else
    echo "Nicht aktualisiert: lokale Änderungen im Checkout stehen im Weg (git status dort prüfen)."
fi
