#!/usr/bin/env bash
# CI for Cinderdice (TEST_STRATEGY §11): document checks, content ID checks, build, tests and content validation.
# Usage: Tools/ci.sh            (from the repository root; needs python3 and a Swift 6 toolchain on PATH)
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$*"; }

if git rev-parse --short HEAD >/dev/null 2>&1; then
    printf 'Cinderdice %s (%s)\n' "$(git rev-parse --short HEAD)" "$(git log -1 --format=%cd --date=short)"
else
    echo "Cinderdice: geen git-checkout (zip?); versie onbekend. Aanbevolen: git clone + git pull."
fi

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

step "Build"
cd Packages/CinderCore
swift build

step "Tests"
log="${TMPDIR:-/tmp}/cinderdice-test.log"
swift test > "$log" 2>&1 || { grep -E "error:|failed" "$log" | head -n 40; echo "swift test faalde"; exit 1; }
grep -E "error:" "$log" | head -n 40 || true
# Count test cases ourselves: Linux and macOS group suites into bundles differently, so summary lines differ.
# Linux: Test Case 'Class.test' passed · macOS: Test Case '-[Module.Class test]' passed
passed=$(grep -cE "^Test Case '.*' passed" "$log" || true)
failed=$(grep -cE "^Test Case '.*' failed" "$log" || true)
for target in CinderCoreTests CinderExpansionTests; do
    classes=$(grep -hoE "class [A-Za-z0-9_]+: XCTestCase" "Tests/$target"/*.swift | awk '{print $2}' | tr -d ':' | paste -sd'|' -)
    n=$(grep -E "^Test Case '.*' passed" "$log" | grep -cE "[^A-Za-z0-9_](${classes})[ .]" || true)
    echo "  $target: $n geslaagd"
done
echo "tests: $passed geslaagd, $failed gefaald"
[ "$failed" -eq 0 ] && [ "$passed" -gt 0 ] && ! grep -q "error:" "$log"

step "Content validation per profile"
for profile in core expanded; do swift run -q cinder-tool validate --profile "$profile"; done
swift run -q cinder-tool validate --profile lab --catalog Tests/CinderCoreTests/Fixtures/catalog_ids.txt

printf '\nCI groen.\n'
