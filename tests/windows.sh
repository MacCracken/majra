#!/bin/sh
# Every offline suite, fuzz harness and example, built for Windows and run there.
# Usage: sh tests/windows.sh               under wine, as CI does
#        LOOPS=10 sh tests/windows.sh      the suites that many times
#        sh tests/windows.sh <ssh-host>    on a real Windows machine (by hand: CI has only wine)
# After `cyrius lib sync --full && cyrius deps`.
#
# It fails if any bundle uses a name that Windows lacks, if a build prints a warning, or if a
# program does not exit 0. A suite also has to report 0 failed.
#
# The host needs OpenSSH and PowerShell. Everything goes to one new directory under the remote
# user's temp directory, which is removed at the end; a program is stopped after 60 s.

HOST=$1
LOOPS=${LOOPS:-1}
# In the temp directory, as the Linux suites are: the queue tests sync every write and are timed,
# and a checkout may sit on a slow disk.
OUT=$(mktemp -d "${TMPDIR:-/tmp}/majra-windows.XXXXXX") || exit 1
NAME=$(basename "$OUT")
trap 'rm -rf "$OUT" "$OUT.tgz"' EXIT
mkdir -p "$OUT/tests/fixtures"
cp tests/fixtures/pg_tls_* "$OUT/tests/fixtures/"
fail=0

SUITES="src/main.cyr tests/test_core.tcyr tests/test_backends.tcyr tests/test_patra_queue.tcyr tests/test_relay_bundle.tcyr tests/test_crew.tcyr"
OTHERS="fuzz/fuzz_heartbeat.fcyr fuzz/fuzz_pubsub.fcyr fuzz/fuzz_queue.fcyr examples/managed_queue.cyr examples/pubsub_tiers.cyr"

echo "--- bundles ---"
undefined=$(cyrius distlib --check 2>&1 | grep -A20 'still undefined' | grep -E 'still undefined|\(x86_64-windows\)')
if [ -n "$undefined" ]; then
    echo "FAIL: names no Windows build can resolve:"
    echo "$undefined"
    fail=1
else
    echo "  nothing undefined"
fi

# An undefined FUNCTION is only a warning in cyrius, and a trap when it is called: read the
# output, never the exit code alone.
echo "--- builds ---"
for src in $SUITES $OTHERS; do
    exe=$(basename "$src" | sed 's/\.[a-z]*$//')
    if ! out=$(cyrius build --win --no-deps "$src" "$OUT/$exe.exe" 2>&1) || echo "$out" | grep -qE 'warning|undefined'; then
        echo "FAIL: $src: the build is not clean:"
        echo "$out"
        fail=1
    fi
done
[ $fail -eq 0 ] || exit 1
echo "  all clean"

if [ -z "$HOST" ]; then
    echo "--- wine ---"
    WINEDEBUG=${WINEDEBUG:--all}
    export WINEDEBUG
    cd "$OUT" || exit 1
    # one <program> <times> <1 when it reports a summary>
    one() {
        i=0
        while [ $i -lt "$2" ]; do
            i=$((i + 1))
            timeout 120 wine "./$1.exe" > "$1.out" 2> "$1.err"
            rc=$?
            if [ $rc -ne 0 ] || { [ "$3" = 1 ] && ! grep -qE '^[1-9][0-9]* passed, 0 failed' "$1.out"; }; then
                echo "FAIL: $1: run $i of $2 exited $rc (124 = stopped after 120 s)"
                grep -h FAIL "$1.out" "$1.err" | head -20
                tail -n 5 "$1.out"
                return 1
            fi
        done
        echo "  $1: $2 of $2 clean  $(grep -E '^[0-9]+ passed' "$1.out")"
    }
    for src in $SUITES; do one "$(basename "$src" | sed 's/\.[a-z]*$//')" "$LOOPS" 1 || fail=1; done
    for src in $OTHERS; do one "$(basename "$src" | sed 's/\.[a-z]*$//')" 1 0 || fail=1; done
    exit $fail
fi

echo "--- $HOST ---"
SSH="ssh -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR"
SCP="scp -q -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR"
cat > "$OUT/run.ps1" <<'PS'
$dir = $PSScriptRoot
Set-Location $dir
tar -xzf t.tgz
$bad = 0
foreach ($exe in Get-ChildItem *.exe) {
    $n = $exe.BaseName
    $t = Get-Date
    $p = Start-Process $exe.FullName -RedirectStandardOutput "$n.out" -RedirectStandardError "$n.err" -PassThru -NoNewWindow
    $null = $p.Handle                       # without this ExitCode stays empty
    if ($p.WaitForExit(60000)) { $rc = $p.ExitCode } else { $p.Kill(); $rc = 'stopped after 60 s' }
    $s = [math]::Round(((Get-Date) - $t).TotalSeconds, 1)
    $sum = Get-Content "$n.out" | Select-String '^\d+ passed' | Select-Object -Last 1
    if ("$rc" -eq '0') { "  ${n}: exit 0, $s s  $sum" }
    else {
        $bad++
        "FAIL: ${n}: exit $rc, $s s  $sum"
        Get-Content "$n.out", "$n.err" | Select-String 'FAIL' | Select-Object -First 20
    }
}
if (-not $exe) { 'FAIL: no program arrived'; $bad++ }
[System.Environment]::OSVersion.VersionString
Set-Location $env:TEMP
Remove-Item -Recurse -Force $dir
exit $bad
PS

# The remote shell may be cmd or PowerShell, and each reads quotes and $ its own way: so the
# commands sent are plain, and everything else is in run.ps1.
tar -C "$OUT" --exclude=run.ps1 -czf "$OUT.tgz" .
DIR=AppData/Local/Temp/$NAME
$SSH "$HOST" "mkdir AppData\\Local\\Temp\\$NAME" > /dev/null || exit 1
$SCP "$OUT.tgz" "$HOST:$DIR/t.tgz" && $SCP "$OUT/run.ps1" "$HOST:$DIR/run.ps1" || exit 1
$SSH "$HOST" "powershell -NoProfile -ExecutionPolicy Bypass -File $DIR/run.ps1"
rc=$?
if [ $rc -eq 0 ]; then echo "all clean on $HOST"; else echo "FAIL on $HOST: $rc"; fi
exit $rc
