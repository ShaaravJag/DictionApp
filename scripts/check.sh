#!/bin/bash
# Is this change safe? Checks formatting, runs the unit tests and builds the app, all at once.
#
#   scripts/check.sh            formatting, unit tests, app build
#   scripts/check.sh --models   the same, then the real speech model tests (a few minutes)
#
# Fix formatting with:  xcrun swift-format format -i -r DictionMac Packages/DictationCore/{Package.swift,Sources,Tests}
set -uo pipefail
cd "$(dirname "$0")/.."

MODELS=0
case "${1:-}" in
  "") ;;
  --models) MODELS=1 ;;
  *) echo "Usage: scripts/check.sh [--models]" >&2; exit 2 ;;
esac

LOGS=build/check
mkdir -p "$LOGS"

format() {
  xcrun swift-format lint --strict --parallel --recursive \
    DictionMac Packages/DictationCore/Package.swift Packages/DictationCore/Sources Packages/DictationCore/Tests
}
unit_tests() { swift test --package-path Packages/DictationCore; }
model_tests() {
  DICTATION_E2E=1 swift test --package-path Packages/DictationCore --filter TranscriberIntegrationTests
}
app_build() {
  xcodebuild -project DictionApp.xcodeproj -scheme DictionMac -configuration Debug \
    -derivedDataPath build/CheckData -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -quiet build
}

FAILED=()
report() {  # name, exit status
  if [ "$2" -eq 0 ]; then
    echo "✓ $1"
  else
    echo "✗ $1 failed ($LOGS/$1.log):"
    grep -E "error:|✘" "$LOGS/$1.log" | grep -vE "xcodebuild\[|DVT" | sort -u | head -20
    FAILED+=("$1")
  fi
}

format > "$LOGS/format.log" 2>&1 & FORMAT=$!
unit_tests > "$LOGS/unit-tests.log" 2>&1 & TESTS=$!
app_build > "$LOGS/app-build.log" 2>&1 & BUILD=$!
wait "$FORMAT"; report format $?
wait "$TESTS"; report unit-tests $?
wait "$BUILD"; report app-build $?

if [ "$MODELS" -eq 1 ]; then
  model_tests > "$LOGS/model-tests.log" 2>&1
  report model-tests $?
fi

if [ "${#FAILED[@]}" -gt 0 ]; then
  echo "Check failed: ${FAILED[*]}"
  exit 1
fi
echo "Check passed in ${SECONDS}s"
