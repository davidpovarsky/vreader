#!/usr/bin/env bash
# Timeout ownership contract: kill only this invocation's test process tree.
# Xcode's shared build daemon belongs to the host, even if a snapshot reports
# no other xcodebuild. No sibling census can authorize its global termination.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN="$HERE/../run-tests.sh"
fails=0
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT
ok() { echo "ok   — $1"; }
fail() { echo "FAIL — $1"; fails=$((fails+1)); }
BIN="$TMP/bin"; mkdir -p "$BIN"
PKILL_LOG="$TMP/pkill.log"; : > "$PKILL_LOG"
cat > "$BIN/xcodebuild" <<'EOF'
#!/usr/bin/env bash
sleep 300
EOF
chmod +x "$BIN/xcodebuild"
cat > "$BIN/pkill" <<EOF
#!/usr/bin/env bash
echo "\$@" >> "$PKILL_LOG"
case "\$*" in *SWBBuildService*) exit 0 ;; esac
exec /usr/bin/pkill "\$@"
EOF
chmod +x "$BIN/pkill"
NONE="$TMP/none.sh"; printf '#!/usr/bin/env bash\nexit 1\n' > "$NONE"; chmod +x "$NONE"
SOME="$TMP/some.sh"; printf '#!/usr/bin/env bash\necho 99999991\n' > "$SOME"; chmod +x "$SOME"

run_wedged() {
    env PATH="$BIN:$PATH" DEVELOPER_DIR=/fake/Xcode.app/Contents/Developer \
        TEST_UDID=FAKE-UDID-0000 TIMEOUT_SECS=2 RUN_TESTS_SIBLING_CMD="$1" \
        TEST_LOG_PATH="$TMP/run.log" bash "$RUN" vreaderTests/Fake 2>&1
}
for census in "$NONE" "$SOME"; do
    : > "$PKILL_LOG"
    OUT="$(run_wedged "$census")"; RC=$?
    if [ "$RC" -eq 3 ] && grep -q "RUN-TESTS RESULT: TIMEOUT" <<<"$OUT"; then
        ok "wedged owned invocation reports TIMEOUT"
    else fail "timeout result (rc=$RC): $(tail -2 <<<"$OUT")"; fi
    if grep -q -- "-9 -P " "$PKILL_LOG"; then
        ok "owned child cleanup remains enabled"
    else fail "missing owned child cleanup"; fi
    if ! grep -q -- "SWBBuildService" "$PKILL_LOG"; then
        ok "shared build daemon remains untouched regardless of census"
    else fail "global shared daemon kill: $(cat "$PKILL_LOG")"; fi
    if [ ! -e "$TMP/run.log.timedout" ]; then
        ok "timeout sentinel cleaned"
    else fail "timeout sentinel leaked"; fi
done

: > "$PKILL_LOG"
cat > "$BIN/xcodebuild" <<'EOF'
#!/usr/bin/env bash
echo "Executed 1 test, with 0 failures"
echo "TEST SUCCEEDED"
EOF
OUT="$(env PATH="$BIN:$PATH" DEVELOPER_DIR=/fake/Xcode.app/Contents/Developer \
    TEST_UDID=FAKE-UDID-0000 TIMEOUT_SECS=2 TEST_LOG_PATH="$TMP/run.log" \
    bash "$RUN" vreaderTests/Fake 2>&1)"; RC=$?
if [ "$RC" -eq 0 ] && grep -q "RUN-TESTS RESULT: SUCCEEDED" <<<"$OUT"; then
    ok "natural finish reports SUCCEEDED"
else fail "natural finish (rc=$RC): $(tail -2 <<<"$OUT")"; fi
if [ ! -s "$PKILL_LOG" ]; then ok "natural finish performs no pkill"; else fail "unexpected cleanup"; fi
if [ "$fails" -eq 0 ]; then echo "ALL PASS"; exit 0; fi
echo "$fails FAILURE(S)"; exit 1
