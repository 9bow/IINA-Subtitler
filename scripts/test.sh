#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
node --test Tests/Plugin.test.js
mkdir -p .build/cache
swiftc -warnings-as-errors -module-cache-path .build/cache/modules \
  Sources/Progress.swift Tests/ProgressTests.swift -o .build/progress-tests
.build/progress-tests
swiftc -warnings-as-errors -module-cache-path .build/cache/modules \
  Sources/TranslationRetry.swift Tests/TranslationRetryTests.swift -o .build/retry-tests
.build/retry-tests
swiftc -warnings-as-errors -module-cache-path .build/cache/modules \
  Sources/{Progress,Audio}.swift Tests/DetectionTests.swift -o .build/detection-tests
.build/detection-tests
if [[ "${1:-}" == "--native" ]]; then
  scripts/build.sh
  node Tests/Integration.mjs --apple
fi
