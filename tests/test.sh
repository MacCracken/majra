#!/bin/sh
# majra test runner — the four offline suites, the relay bundle, Windows, then the benches.
# Usage: sh tests/test.sh   (after `cyrius lib sync --full && cyrius deps`)
# --no-deps as in CI: a build that re-resolves deps perturbs ./lib/'s include order.

BUILD="build"
mkdir -p "$BUILD"

echo "=== majra test suite ==="

echo "--- core tests ---"
cyrius build --no-deps src/main.cyr "$BUILD/majra" && "$BUILD/majra"
CORE=$?

echo ""
echo "--- expanded tests ---"
cyrius build --no-deps tests/test_core.tcyr "$BUILD/test_core" && "$BUILD/test_core"
EXPANDED=$?

echo ""
echo "--- backend tests ---"
cyrius build --no-deps tests/test_backends.tcyr "$BUILD/test_backends" && "$BUILD/test_backends"
BACKEND=$?

echo ""
echo "--- patra-queue tests ---"
cyrius build --no-deps tests/test_patra_queue.tcyr "$BUILD/test_patra_queue" && "$BUILD/test_patra_queue"
PATRA=$?

echo ""
echo "--- relay bundle ---"
# Every target this machine can run; CI runs all three.
TARGETS=x86_64
if command -v qemu-aarch64 > /dev/null; then TARGETS="$TARGETS aarch64"; else echo "not run: aarch64 (no qemu-aarch64)"; fi
if command -v wine > /dev/null; then TARGETS="$TARGETS windows"; else echo "not run: windows (no wine)"; fi
sh tests/relay-targets.sh $TARGETS
RELAY=$?

echo ""
echo "--- windows ---"
WINDOWS=0
if command -v wine > /dev/null; then sh tests/windows.sh; WINDOWS=$?; else echo "not run (no wine)"; fi

echo ""
echo "=== Results ==="
[ $CORE -eq 0 ] && echo "  core:        PASS" || echo "  core:        FAIL ($CORE)"
[ $EXPANDED -eq 0 ] && echo "  expanded:    PASS" || echo "  expanded:    FAIL ($EXPANDED)"
[ $BACKEND -eq 0 ] && echo "  backend:     PASS" || echo "  backend:     FAIL ($BACKEND)"
[ $PATRA -eq 0 ] && echo "  patra-queue: PASS" || echo "  patra-queue: FAIL ($PATRA)"
[ $RELAY -eq 0 ] && echo "  relay:       PASS ($TARGETS)" || echo "  relay:       FAIL ($RELAY)"
[ $WINDOWS -eq 0 ] && echo "  windows:     PASS (or not run: see above)" || echo "  windows:     FAIL ($WINDOWS)"

echo ""
echo "--- benchmarks ---"
cyrius bench benches/bench_all.bcyr

[ $CORE -eq 0 ] && [ $EXPANDED -eq 0 ] && [ $BACKEND -eq 0 ] && [ $PATRA -eq 0 ] && [ $RELAY -eq 0 ] && [ $WINDOWS -eq 0 ]
