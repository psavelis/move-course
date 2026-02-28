#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "=== Move Course: Build & Test All Modules ==="
echo ""

PASS=0
FAIL=0
SKIP=0

for dir in "$ROOT_DIR"/modules/*/; do
    if [ ! -f "$dir/Move.toml" ]; then
        echo "⏭  $(basename "$dir") — no Move.toml, skipping"
        SKIP=$((SKIP + 1))
        continue
    fi

    MODULE_NAME=$(basename "$dir")
    echo "▶  $MODULE_NAME"

    if (cd "$dir" && sui move build 2>&1); then
        echo "   ✓ build"
    else
        echo "   ✗ build FAILED"
        FAIL=$((FAIL + 1))
        continue
    fi

    if (cd "$dir" && sui move test 2>&1); then
        echo "   ✓ test"
        PASS=$((PASS + 1))
    else
        echo "   ✗ test FAILED"
        FAIL=$((FAIL + 1))
    fi

    echo ""
done

echo "=== Results ==="
echo "Passed: $PASS  |  Failed: $FAIL  |  Skipped: $SKIP"

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
