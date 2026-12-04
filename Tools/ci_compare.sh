#!/usr/bin/env bash
# Proof that Tools/ci_fast.sh checks exactly what the reference Tools/ci.sh checks (DECISION_LOG F5-27).
# Runs the reference CI once and the new CI N times (default 2) on the current checkout, then compares:
# per-test outcomes, the per-target counts, the content validation output including content hashes, and that
# the working tree (golden files and fixtures included) is byte-for-byte unchanged by the runs.
# Usage: Tools/ci_compare.sh [N]
set -euo pipefail
cd "$(dirname "$0")/.."
runs="${1:-2}"
case "$runs" in ''|*[!0-9]*|0) echo "gebruik: Tools/ci_compare.sh [aantal runs van ci_fast.sh, ≥ 1]"; exit 2 ;; esac

out="$(mktemp -d "${TMPDIR:-/tmp}/cinderdice-compare.XXXXXX")"
echo "vergelijkingsmap: $out"
# Snapshot of the whole working tree (tracked and untracked, .gitignore respected) as a git tree hash, built in a
# throwaway index so the real index is untouched.
snapshot() { rm -f "$out/index"; GIT_INDEX_FILE="$out/index" git add -A . && GIT_INDEX_FILE="$out/index" git write-tree; }
before="$(snapshot)"
echo "werkmap vooraf: tree $before$( [ -z "$(git status --porcelain)" ] && echo ' (schoon t.o.v. HEAD)' || echo ' (met lokale wijzigingen)')"

seconds() { date +%s; }

echo "== referentie: Tools/ci.sh"
t=$(seconds)
Tools/ci.sh > "$out/old.out" 2>&1 || { tail -n 30 "$out/old.out"; echo "FOUT: Tools/ci.sh faalde"; exit 1; }
echo "   klaar in $(( $(seconds) - t )) s"
cp "${TMPDIR:-/tmp}/cinderdice-test.log" "$out/old.log"

args=(--old-out "$out/old.out" --old-log "$out/old.log")
for i in $(seq 1 "$runs"); do
    echo "== nieuw, run $i: Tools/ci_fast.sh"
    t=$(seconds)
    Tools/ci_fast.sh > "$out/new$i.out" 2>&1 || { tail -n 30 "$out/new$i.out"; echo "FOUT: Tools/ci_fast.sh faalde (run $i)"; exit 1; }
    echo "   klaar in $(( $(seconds) - t )) s"
    results="$(sed -n 's/^resultaten: //p' "$out/new$i.out" | tail -n 1)"
    [ -f "$results" ] || { echo "FOUT: resultaten van run $i niet gevonden"; exit 1; }
    cp "$results" "$out/new$i.results"
    args+=(--new-out "$out/new$i.out" --new-results "$out/new$i.results")
done

echo "== vergelijking"
python3 Tools/ci_testcheck.py compare "${args[@]}"
after="$(snapshot)"
if [ "$after" != "$before" ]; then
    echo "FOUT: de CI-runs hebben bestanden in de repository gewijzigd of aangemaakt (tree $before → $after):"
    git diff --stat "$before" "$after"
    exit 1
fi
echo "werkmap achteraf: tree $after, identiek (geen golden-, fixture- of andere bestanden gewijzigd)"
grep -h "contentHash" "$out/old.out" | sed 's/^/   /'
printf '\nVergelijking geslaagd: %s run(s) van Tools/ci_fast.sh gelijk aan Tools/ci.sh.\n' "$runs"
