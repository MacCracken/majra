#!/bin/sh
# The two small bundles, dist/majra-relay.cyr and dist/majra-crew.cyr, on the targets they
# promise: Linux on x86_64, aarch64 and riscv64, and Windows.
# Usage: sh tests/relay-targets.sh [x86_64|aarch64|riscv64|windows ...]    (none named: all)
#        LOOPS=25 sh tests/relay-targets.sh windows                        (repeat each run)
#
# For each bundle: it is what src/ makes, and distlib finds every name it uses on every target.
# For each target: the bundle's suite builds without a warning, reports 0 failed, and prints
# exactly what the x86_64 build prints. A missing qemu or wine is a failure here: name only the
# targets to run. After `cyrius lib sync --full && cyrius deps`.

LOOPS=${LOOPS:-1}
WINEDEBUG=${WINEDEBUG:--all}
export WINEDEBUG
mkdir -p build
[ $# -gt 0 ] || set -- x86_64 aarch64 riscv64 windows
fail=0

run() {
    case $1 in
        x86_64)  "./$2" ;;
        windows) wine "./$2" ;;
        *)       "qemu-$1" "./$2" ;;
    esac
}

# Build and run the suite of bundle $1 for target $2; its output stays in
# build/<bundle>_bundle_<target>.out.
check() {
    case $2 in
        x86_64)          flag= ;;
        aarch64|riscv64) flag=--$2 ;;
        windows)         flag=--win ;;
        *) echo "FAIL: unknown target '$2' (x86_64, aarch64, riscv64 or windows)"; return 1 ;;
    esac
    bin=build/$1_bundle_$2
    ref=build/$1_bundle_x86_64.out
    rm -f "$bin" "$bin.out"
    # An undefined FUNCTION is only a warning in cyrius, and a trap when it is called: read the
    # output, never the exit code alone. $flag is unquoted on purpose: empty for the host.
    if ! out=$(cyrius build $flag --no-deps "$suite" "$bin" 2>&1) || echo "$out" | grep -qE 'warning|undefined|error'; then
        echo "FAIL: $2: the build is not clean:"
        echo "$out"
        return 1
    fi
    i=0
    while [ $i -lt "$LOOPS" ]; do
        i=$((i + 1))
        run "$2" "$bin" > "$bin.out" 2> "$bin.err"
        rc=$?
        if [ $rc -ne 0 ] || ! grep -qE '^[1-9][0-9]* passed, 0 failed' "$bin.out"; then
            echo "FAIL: $2: run $i of $LOOPS exited $rc"
            tail -n 20 "$bin.out"
            tail -n 20 "$bin.err"
            return 1
        fi
        if ! cmp -s "$bin.out" "$ref"; then
            echo "FAIL: $2: run $i of $LOOPS printed something else than x86_64:"
            diff "$ref" "$bin.out"
            return 1
        fi
    done
    echo "  $2: $LOOPS of $LOOPS clean — $(grep -E '^[0-9]+ passed' "$bin.out")"
}

current=$(cyrius distlib --check 2>&1)
for bundle in relay crew; do
    file=dist/majra-$bundle.cyr
    case $bundle in
        relay) suite=tests/test_relay_bundle.tcyr ;;
        crew)  suite=tests/test_crew.tcyr ;;
    esac
    echo "--- $file ---"
    if ! echo "$current" | grep -q "current: $file\$"; then
        echo "FAIL: $file is not what src/ makes. Run 'cyrius distlib $bundle' and commit it."
        fail=1
    fi
    if echo "$current" | grep -q "majra-$bundle.cyr: .*undefined"; then
        echo "FAIL: $file has undefined names:"
        echo "$current" | sed -n "/majra-$bundle.cyr: .*undefined/,/sidecar:/p"
        fail=1
    fi
    [ $fail -eq 0 ] && echo "  current, and nothing undefined on any target"

    # x86_64 always runs, first: the others are compared with it.
    echo "--- $suite ---"
    check $bundle x86_64 || exit 1
    for target in "$@"; do
        [ "$target" = x86_64 ] && continue
        check $bundle "$target" || fail=1
    done
done
exit $fail
