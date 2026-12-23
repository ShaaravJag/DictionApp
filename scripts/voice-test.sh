#!/bin/bash
# How well does DictionApp understand your voice?
#
#   scripts/voice-test.sh record    read about 40 sentences aloud (5 minutes; stop and carry on any time)
#   scripts/voice-test.sh delete    delete the recordings and results
#
# Everything stays on this Mac, in ~/Library/Application Support/DictionApp/Voice Test.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --package-path Packages/DictationCore --product VoiceTest --quiet
exec Packages/DictationCore/.build/debug/VoiceTest "$@"
