#!/usr/bin/env bash
# Fast CI for Cinderdice (DECISION_LOG F5-27), on trial next to the reference Tools/ci.sh, which stays unchanged.
# The same tests and validations, run faster, with a stricter check that every test really ran and passed:
#   - tests are built once in release mode (-enable-testing; plain release settings, because Xcode's Swift Build
#     always plans release as a whole-module build and fails with -no-whole-module-optimization), then run
#     without rebuilding; the debug cinder-tool that CombatResumeTests (DT-10) calls is built too;
#   - all test classes except SaveV2FreezeTests run in parallel: one worker per CPU core, each running one class
#     at a time through the test bundle directly (`swift test --parallel` is not used: its result file cannot tell
#     a skipped test from a passed one, and SwiftPM's .build lock would serialise parallel `swift test` calls);
#     every class writes its own full XCTest log; SaveV2FreezeTests runs afterwards in a separate serial round,
#     because it counts temporary directories system-wide (F5-27 option A);
#   - inventory check (Tools/ci_testcheck.py): `swift test list` must equal the func test…() declarations, and
#     both rounds together must contain every listed test exactly once, passed; a failed, skipped, crashed,
#     duplicate or unlisted test turns CI red;
#   - a unique work directory via mktemp; CINDER_WRITE_GOLDEN must be unset.
# Usage: Tools/ci_fast.sh       (from anywhere; needs python3 and a Swift 6 toolchain on PATH)
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(pwd)"

step() { printf '\n== %s\n' "$*"; }

if git rev-parse --short HEAD >/dev/null 2>&1; then
    printf 'Cinderdice %s (%s)\n' "$(git rev-parse --short HEAD)" "$(git log -1 --format=%cd --date=short)"
else
    echo "Cinderdice: geen git-checkout (zip?); versie onbekend. Aanbevolen: git clone + git pull."
fi

step "Environment"
if [ -n "${CINDER_WRITE_GOLDEN+set}" ]; then
    echo "FOUT: CINDER_WRITE_GOLDEN is gezet ('${CINDER_WRITE_GOLDEN}'); dan kunnen tests golden-bestanden herschrijven."
    echo "Haal de variabele weg (unset CINDER_WRITE_GOLDEN) en start de CI opnieuw."
    exit 1
fi
echo "CINDER_WRITE_GOLDEN: niet gezet"
work="$(mktemp -d "${TMPDIR:-/tmp}/cinderdice-ci.XXXXXX")"
log="$work/test.log"
inventory="$work/inventory.txt"
echo "werkmap: $work"

step "CI self-test"
python3 Tools/ci_testcheck.py selftest

step "Document references"
python3 Tools/check_doc_refs.py

step "Catalog IDs = pack IDs (387, D36)"
python3 Tools/catalog_to_packs.py --check

step "Toolchain"
if [ "$(uname)" = "Darwin" ]; then
    dev="$(xcode-select -p 2>/dev/null || true)"
    echo "developer dir: ${dev:-<geen>}"
    case "$dev" in
        *CommandLineTools*|"")
            echo "FOUT: alleen de Command Line Tools zijn actief; daarin zit XCTest niet, dus 'swift test' kan niet draaien."
            echo "Installeer Xcode (App Store) en kies het met:"
            echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
            exit 1 ;;
    esac
fi
swift --version

step "Build (release tests, once)"
cd Packages/CinderCore
config=(-c release -Xswiftc -enable-testing)
swift build "${config[@]}" --build-tests
bin="$(swift build "${config[@]}" --show-bin-path)"
tool="$bin/cinder-tool"
[ -x "$tool" ] || { echo "FOUT: $tool ontbreekt na de build"; exit 1; }
echo "cinder-tool: $tool"
# CombatResumeTests (DT-10) runs the debug cinder-tool at .build/debug/cinder-tool as a separate process.
swift build --product cinder-tool
[ -x .build/debug/cinder-tool ] || { echo "FOUT: .build/debug/cinder-tool ontbreekt na de build"; exit 1; }

step "Test inventory"
swift test list "${config[@]}" --skip-build > "$inventory" 2> "$work/inventory.err" || { cat "$work/inventory.err"; echo "swift test list faalde"; exit 1; }
python3 "$root/Tools/ci_testcheck.py" inventory --list "$inventory" --tests-dir Tests

step "Tests (parallel round per class, then SaveV2FreezeTests serially)"
# Test bundles: SwiftPM on Linux makes one <Package>PackageTests.xctest; Xcode's Swift Build on macOS can make one
# bundle per test target (<Module>.xctest). Each class runs in the bundle of its own module, else in the only bundle.
case "$bin" in *[[:space:]]*) echo "FOUT: het bouwpad bevat spaties: $bin"; exit 1 ;; esac
bundles=(); for b in "$bin"/*.xctest; do [ -e "$b" ] && bundles+=("$b"); done
[ "${#bundles[@]}" -gt 0 ] || { echo "FOUT: geen testbundel (*.xctest) in $bin; inhoud:"; ls "$bin"; exit 1; }
echo "testbundels: ${bundles[*]##*/}"
bundle_for() {
    if [ -e "$bin/${1%%.*}.xctest" ]; then echo "$bin/${1%%.*}.xctest"
    elif [ "${#bundles[@]}" -eq 1 ]; then echo "${bundles[0]}"
    else echo "FOUT: geen testbundel voor $1 (gevonden: ${bundles[*]##*/})" >&2; return 1; fi
}
serial_class=SaveV2FreezeTests
serial_spec="$(cut -d/ -f1 "$inventory" | sort -u | grep -E "\.${serial_class}\$" || true)"
[ "$(printf '%s' "$serial_spec" | grep -c .)" -eq 1 ] || { echo "FOUT: klasse $serial_class niet precies één keer in de inventaris"; exit 1; }
# Heaviest classes first so the workers finish together; the order only affects speed, never what runs.
heavy="ResumeCoverageTests BossRulesTests CombinationMatrixTests CombatEngineTests ComboDetectorTests AutosaveTests RunManagerTests CombatResumeTests"
cut -d/ -f1 "$inventory" | sort -u | grep -vxF "$serial_spec" > "$work/classes.all"
{ for h in $heavy; do grep -E "\.${h}\$" "$work/classes.all" || true; done
  grep -vE "\.($(echo "$heavy" | tr ' ' '|'))\$" "$work/classes.all" || true; } > "$work/classes"
[ "$(sort "$work/classes")" = "$(sort "$work/classes.all")" ] || { echo "FOUT: klassenlijst onvolledig"; exit 1; }
mkdir -p "$work/logs"
while read -r spec; do printf '%s %s\n' "$spec" "$(bundle_for "$spec")"; done < "$work/classes" > "$work/jobs"
[ "$(grep -c . "$work/jobs")" -eq "$(grep -c . "$work/classes")" ] && [ -z "$(awk 'NF != 2 || !system("test -e " $2) == 0' "$work/jobs")" ] \
    || { echo "FOUT: niet elke klasse heeft een bestaande testbundel:"; cat "$work/jobs"; exit 1; }
serial_bundle="$(bundle_for "$serial_spec")"
run_class() {   # $1 = Module.Class, $2 = bundle; one class, full log, failure recorded; same checks on Linux and macOS
    if [ "$(uname)" = "Darwin" ]; then xcrun xctest -XCTest "$1" "$2" > "$work/logs/$1.log" 2>&1
    else "$2" "$1" > "$work/logs/$1.log" 2>&1; fi || echo "$1" >> "$work/failed"
}
export -f run_class; export work
jobs="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
echo "parallel: $(grep -c . "$work/classes") klassen over $jobs werkers; serieel: $serial_spec"
xargs -P "$jobs" -L 1 bash -c 'run_class "$1" "$2"' _ < "$work/jobs"
run_class "$serial_spec" "$serial_bundle"
mv "$work/logs/$serial_spec.log" "$log"
if [ -s "$work/failed" ]; then
    while read -r spec; do
        f="$work/logs/$spec.log"; [ -f "$f" ] || f="$log"
        echo "-- $spec faalde:"; grep -E "error:|failed|Fatal" "$f" | head -n 20
    done < "$work/failed"
    echo "swift tests faalden (logs: $work/logs, $log)"; exit 1
fi
echo "testlogs: $work/logs (parallel, één per klasse), $log (serieel)"
parallel_logs=(); for f in "$work"/logs/*.log; do parallel_logs+=(--parallel-log "$f"); done
python3 "$root/Tools/ci_testcheck.py" results --list "$inventory" "${parallel_logs[@]}" --log "$log" \
    --serial-class "$serial_class" --results-out "$work/results.txt"
echo "resultaten: $work/results.txt"
! grep -l "error:" "$work"/logs/*.log "$log" >/dev/null || { grep -h "error:" "$work"/logs/*.log "$log" | head -n 40; echo "FOUT: 'error:' in een testlog"; exit 1; }

step "Content validation per profile"
for profile in core expanded; do "$tool" validate --profile "$profile"; done
"$tool" validate --profile lab --catalog Tests/CinderCoreTests/Fixtures/catalog_ids.txt

printf '\nCI groen.\n'
