#!/usr/bin/env bash
# Runs the real recognition on a local sample and scores it (docs/DECISIONS.md D-022).
#   scripts/bench-recognition.sh <name> [--baseline <older-name>]
# Uses LocalSamples/GPG_bearbeitbar.pdf (or $BENCH_PDF) and its *.reference.json; runs land in LocalSamples/bench/.
# BENCH_MULTIPASS=1 turns on the "Mehrfacherkennung" (the text must stay that of the single pass; the second readings
# are listed per line), BENCH_SECOND_SCALE=<x> sets the second rendering's scale (default 0.7), D-054.
# Marks and suggestions with the second pass: word-review-bench dump … --multipass, then measure.
source "$(dirname "$0")/common.sh"
NAME="${1:?Aufruf: scripts/bench-recognition.sh <name> [--baseline <name>]}"; shift
PDF="${BENCH_PDF:-$ROOT/LocalSamples/GPG_bearbeitbar.pdf}"
REF="${PDF%.pdf}.reference.json"
OUT="$ROOT/LocalSamples/bench"
mkdir -p "$OUT"
step "recognition-bench bauen"
(cd "$PACKAGE_DIR" && swift build -c release --product recognition-bench >/dev/null)
step "Erkennung: $(basename "$PDF")"
"$PACKAGE_DIR/.build/release/recognition-bench" "$PDF" "$OUT/$NAME.json"
EXTRA=()
if [[ "${1:-}" == "--baseline" ]]; then EXTRA=(--baseline "$OUT/$2.json"); shift 2; fi
python3 "$ROOT/scripts/score-recognition.py" "$OUT/$NAME.json" --ref "$REF" ${EXTRA[@]+"${EXTRA[@]}"} "$@"
