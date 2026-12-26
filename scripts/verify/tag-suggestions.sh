#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
# Score the tag engines (ADR-0021): hide each saved item's tags, suggest from the rest, and count what comes back.
#   MODEL=1          add Apple's on-device model (needs a Mac with Apple Intelligence turned on)
#   LIBRARY=<file>   use another library instead of fixtures/tagging/library.json
export TAG_EVAL=1
if [ -n "${MODEL:-}" ]; then export TAG_EVAL=all; fi
if [ -n "${LIBRARY:-}" ]; then export TAG_EVAL_LIBRARY="$LIBRARY"; fi
swift test --package-path apple/SatchelKit --filter TagEvaluationTests
