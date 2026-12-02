#!/usr/bin/env bash
# CI for Cinderdice (TEST_STRATEGY §11): document checks, content ID checks, build, tests and content validation.
# Usage: Tools/ci.sh            (from the repository root; needs python3 and a Swift 6 toolchain on PATH)
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$*"; }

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
swift test 2>&1 | tee /tmp/cinderdice-test.log | grep -E "error:|Executed [0-9]+ tests" | tail -n 20
grep -q "with 0 failures" /tmp/cinderdice-test.log && ! grep -q "error:" /tmp/cinderdice-test.log

step "Content validation per profile"
for profile in core expanded; do swift run -q cinder-tool validate --profile "$profile"; done
swift run -q cinder-tool validate --profile lab --catalog Tests/CinderCoreTests/Fixtures/catalog_ids.txt

printf '\nCI groen.\n'
