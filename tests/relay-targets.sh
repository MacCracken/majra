#!/bin/sh
# dist/majra-relay.cyr on the targets it promises: x86_64 Linux, aarch64 Linux, Windows.
# Usage: sh tests/relay-targets.sh [x86_64|aarch64|windows ...]    (none named: all three)
#        LOOPS=25 sh tests/relay-targets.sh windows                (repeat each run)
#
# For the bundle: it is what src/ makes, and distlib finds every name it uses on every target.
# For each target: tests/test_relay_bundle.tcyr builds without a warning, reports 0 failed, and
# prints exactly what the x86_64 build prints. A missing qemu-aarch64 or wine is a failure
# here: name only the targets to run. After `cyrius lib sync --full && cyrius deps`.

SUITE=tests/test_relay_bundle.tcyr
BUNDLE=dist/majra-relay.cyr
LOOPS=${LOOPS:-1}
WINEDEBUG=${WINEDEBUG:--all}
export WINEDEBUG
mkdir -p build
[ $# -gt 0 ] || set -- x86_64 aarch64 windows
fail=0

# An undefined FUNCTION is only a warning in cyrius, and a trap when it is called: read the
# output, never the exit code alone.
echo "--- $BUNDLE ---"
out=$(cyrius distlib --check 2>&1)
if ! echo "$out" | grep -q "current: $BUNDLE\$"; then
    echo "FAIL: $BUNDLE is not what src/ makes. Run 'cyrius distlib relay' and commit it."
    fail=1
fi
if echo "$out" | grep -q "majra-relay.cyr: .*undefined"; then
    echo "FAIL: $BUNDLE has undefined names:"
    echo "$out" | sed -n '/majra-relay.cyr: .*undefined/,/sidecar:/p'
    fail=1
fi
[ $fail -eq 0 ] && echo "  current, and nothing undefined on any target"

run() {
    case $1 in
        x86_64)  "./build/relay_bundle_$1" ;;
        aarch64) qemu-aarch64 "./build/relay_bundle_$1" ;;
        windows) wine "./build/relay_bundle_$1" ;;
    esac
}

# Build and run for one target; its output stays in build/relay_bundle_<target>.out.
check() {
    case $1 in
        x86_64)  flag= ;;
        aarch64) flag=--aarch64 ;;
        windows) flag=--win ;;
        *) echo "FAIL: unknown target '$1' (x86_64, aarch64 or windows)"; return 1 ;;
    esac
    bin=build/relay_bundle_$1
    rm -f "$bin" "$bin.out"
    # $flag is unquoted on purpose: empty for the host.
    if ! out=$(cyrius build $flag --no-deps "$SUITE" "$bin" 2>&1) || echo "$out" | grep -qE 'warning|undefined|error'; then
        echo "FAIL: $1: the build is not clean:"
        echo "$out"
        return 1
    fi
    i=0
    while [ $i -lt "$LOOPS" ]; do
        i=$((i + 1))
        run "$1" > "$bin.out" 2> "$bin.err"
        rc=$?
        if [ $rc -ne 0 ] || ! grep -qE '^[1-9][0-9]* passed, 0 failed' "$bin.out"; then
            echo "FAIL: $1: run $i of $LOOPS exited $rc"
            tail -n 20 "$bin.out"
            tail -n 20 "$bin.err"
            return 1
        fi
        if ! cmp -s "$bin.out" build/relay_bundle_x86_64.out; then
            echo "FAIL: $1: run $i of $LOOPS printed something else than x86_64:"
            diff build/relay_bundle_x86_64.out "$bin.out"
            return 1
        fi
    done
    echo "  $1: $LOOPS of $LOOPS clean — $(grep -E '^[0-9]+ passed' "$bin.out")"
}

# x86_64 always runs, first: the others are compared with it.
echo "--- $SUITE ---"
check x86_64 || exit 1
for target in "$@"; do
    [ "$target" = x86_64 ] && continue
    check "$target" || fail=1
done
exit $fail
