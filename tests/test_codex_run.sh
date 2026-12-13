#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
CODEX_RUN="$REPO_ROOT/bin/codex-run"
INSTALL_SH="$REPO_ROOT/install.sh"

bash -n "$CODEX_RUN"
bash -n "$INSTALL_SH"
echo "[PASS] bash -n syntax (codex-run & install.sh)"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

export XDG_STATE_HOME="$TMP_ROOT/state"
WORK="$TMP_ROOT/repo"
mkdir -p "$WORK"
touch "$WORK/shot.png" "$WORK/bad,name.png"
printf 'file prompt\n' > "$WORK/task.md"

MOCK="$TMP_ROOT/mock-codex"
cat > "$MOCK" <<'EOF'
#!/bin/bash
echo "ARGS: $*"
if [[ -n "${MOCK_LEAD_LINES:-}" ]]; then
  i=0
  while [[ "$i" -lt "$MOCK_LEAD_LINES" ]]; do
    echo "warning line $i"
    i=$((i + 1))
  done
fi
if [[ "${MOCK_MODE:-text}" == "json" ]]; then
  printf '{"type":"thread.started","thread_id":"%s"}\n' "${MOCK_SID}"
elif [[ "${MOCK_MODE:-text}" == "nosid" ]]; then
  echo "no session header here"
else
  echo "SESSION ID: ${MOCK_SID}"
fi
if [[ -n "${MOCK_SLEEP:-}" ]]; then
  sleep "$MOCK_SLEEP" &
  wait $!
fi
exit "${MOCK_EXIT:-0}"
EOF
chmod +x "$MOCK"

SID_MAIN="11111111-1111-1111-1111-111111111111"
SID_RO="22222222-2222-2222-2222-222222222222"
SID_FORK="33333333-3333-3333-3333-333333333333"
SID_JSON="44444444-4444-4444-4444-444444444444"
SID_OTHER="55555555-5555-5555-5555-555555555555"

# 1. Explicit --session must not create last_session_id
OUT=$(cd "$WORK" && MOCK_SID="$SID_OTHER" CODEX_BIN="$MOCK" "$CODEX_RUN" --session "$SID_OTHER" <<< "hi")
STATE_SUB=$(ls -d "$XDG_STATE_HOME"/codex-run/*)
test ! -f "$STATE_SUB/last_session_id"
echo "[PASS] explicit --session does not create last_session_id"

# 2. Normal writable exec with -i uses -- delimiter and sets last_session_id
OUT=$(cd "$WORK" && MOCK_SID="$SID_MAIN" CODEX_BIN="$MOCK" "$CODEX_RUN" -i "$WORK/shot.png" -m gpt-test -e high <<< "main task")
echo "$OUT" | grep -q -- "-i $WORK/shot.png -- -"
echo "$OUT" | grep -q -- "-m gpt-test"
echo "$OUT" | grep -q -- 'model_reasoning_effort="high"'
test "$(cat "$STATE_SUB/last_session_id")" = "$SID_MAIN"
echo "[PASS] writable exec with -i -- -, -m, -e, last_session_id"

# 3. --read-only does not overwrite last_session_id
OUT=$(cd "$WORK" && MOCK_SID="$SID_RO" CODEX_BIN="$MOCK" "$CODEX_RUN" --read-only <<< "side question")
test "$(cat "$STATE_SUB/last_session_id")" = "$SID_MAIN"
echo "$OUT" | grep -q "SESSION_ID: $SID_RO"
echo "[PASS] --read-only preserves last_session_id"

# 4. Failed writable exec does not wipe existing last_session_id
set +e
OUT=$(cd "$WORK" && MOCK_SID="$SID_OTHER" MOCK_EXIT=1 CODEX_BIN="$MOCK" "$CODEX_RUN" <<< "failing task")
RC=$?
set -e
test "$RC" -eq 1
test "$(cat "$STATE_SUB/last_session_id")" = "$SID_MAIN"
echo "[PASS] failed exec preserves last_session_id"

# 5. --fork preserves last_session_id
OUT=$(cd "$WORK" && MOCK_SID="$SID_FORK" CODEX_BIN="$MOCK" "$CODEX_RUN" --fork --read-only <<< "branch")
test "$(cat "$STATE_SUB/last_session_id")" = "$SID_MAIN"
echo "$OUT" | grep -q "PARENT_SESSION_ID: $SID_MAIN"
echo "$OUT" | grep -q "SESSION_ID: $SID_FORK"
echo "[PASS] --fork preserves last_session_id"

# 6. --review default (--uncommitted) preserves last_session_id
OUT=$(cd "$WORK" && MOCK_SID="$SID_OTHER" CODEX_BIN="$MOCK" "$CODEX_RUN" --review </dev/null)
echo "$OUT" | grep -q -- "--uncommitted"
test "$(cat "$STATE_SUB/last_session_id")" = "$SID_MAIN"
echo "[PASS] --review default works and preserves last_session_id"

# 7. JSON thread.started extraction past 90 warning lines
OUT=$(cd "$WORK" && MOCK_MODE=json MOCK_LEAD_LINES=90 MOCK_SID="$SID_JSON" CODEX_BIN="$MOCK" "$CODEX_RUN" --read-only --codex-arg --json <<< "json")
echo "$OUT" | grep -q "SESSION_ID: $SID_JSON"
echo "[PASS] JSON thread.started extraction past 90 lines"

# 8. Resume SID honesty & mismatch warning
OUT=$(cd "$WORK" && MOCK_MODE=nosid CODEX_BIN="$MOCK" "$CODEX_RUN" --session "$SID_MAIN" <<< "hi")
echo "$OUT" | grep -q "SESSION_ID: unknown"
echo "$OUT" | grep -q "REQUESTED_SESSION_ID: $SID_MAIN"
OUT=$(cd "$WORK" && MOCK_SID="$SID_OTHER" CODEX_BIN="$MOCK" "$CODEX_RUN" --session "$SID_MAIN" <<< "hi")
echo "$OUT" | grep -q "WARNING:"
echo "[PASS] resume SID honesty & mismatch warning"

# 9. Negative validation guards
expect_fail() {
  local label="$1"; shift
  if (cd "$WORK" && CODEX_BIN="$MOCK" "$@" >/dev/null 2>&1); then
    echo "[FAIL] expected failure for: $label" >&2
    exit 1
  fi
  echo "[PASS] blocked: $label"
}
expect_fail "invalid --session unknown" "$CODEX_RUN" --session unknown <<< "hi"
expect_fail "invalid --effort ultra" "$CODEX_RUN" -e ultra <<< "hi"
expect_fail "--read-only + --yolo" "$CODEX_RUN" --read-only --codex-arg --yolo <<< "hi"
expect_fail "--read-only + --dangerously-bypass" "$CODEX_RUN" --read-only --codex-arg --dangerously-bypass-approvals-and-sandbox <<< "hi"
expect_fail "--read-only + -s danger-full-access" "$CODEX_RUN" --read-only --codex-arg -s --codex-arg danger-full-access <<< "hi"
expect_fail "--read-only + -c Sandbox_Mode=..." "$CODEX_RUN" --read-only --codex-arg -c --codex-arg 'Sandbox_Mode="danger-full-access"' <<< "hi"
expect_fail "--read-only + --worktree" "$CODEX_RUN" --read-only --codex-arg --worktree <<< "hi"
expect_fail "--review + --uncommitted + prompt" "$CODEX_RUN" --review --codex-arg --uncommitted "focus"
expect_fail "comma in -i filename" "$CODEX_RUN" -i "$WORK/bad,name.png" <<< "hi"
expect_fail "-f + positional prompt" "$CODEX_RUN" -f "$WORK/task.md" "extra"

# 10. Non-quiet SIGTERM terminates nested child tree quickly
T0=$(date +%s)
(cd "$WORK" && exec env MOCK_SID="$SID_RO" MOCK_SLEEP=30 CODEX_BIN="$MOCK" "$CODEX_RUN" --read-only <<< "slow" >"$TMP_ROOT/sig.out" 2>&1) &
WRAP_PID=$!
sleep 0.5
kill -TERM "$WRAP_PID"
set +e
wait "$WRAP_PID"
SIG_RC=$?
set -e
T1=$(date +%s)
ELAPSED=$((T1 - T0))
test "$SIG_RC" -eq 143
test "$ELAPSED" -lt 5
grep -q "CODEX_EXIT_CODE: 143" "$TMP_ROOT/sig.out"
echo "[PASS] non-quiet SIGTERM killed child tree in ${ELAPSED}s"

# 11. install.sh local install & uninstall in isolated HOME
FAKE_HOME_1="$TMP_ROOT/home1"
mkdir -p "$FAKE_HOME_1"
HOME="$FAKE_HOME_1" "$INSTALL_SH" >/dev/null
test -x "$FAKE_HOME_1/.local/bin/codex-run"
test -f "$FAKE_HOME_1/.gemini/config/skills/codex-collab/SKILL.md"
HOME="$FAKE_HOME_1" "$INSTALL_SH" --uninstall >/dev/null
test ! -e "$FAKE_HOME_1/.local/bin/codex-run"
test ! -e "$FAKE_HOME_1/.gemini/config/skills/codex-collab"
echo "[PASS] install.sh local install & uninstall"

# 12. install.sh piped via stdin (simulating curl | bash) using file:// raw base
FAKE_HOME_2="$TMP_ROOT/home2"
mkdir -p "$FAKE_HOME_2"
HOME="$FAKE_HOME_2" CODEX_COLLAB_RAW_BASE="file://$REPO_ROOT" bash < "$INSTALL_SH" >/dev/null
test -x "$FAKE_HOME_2/.local/bin/codex-run"
test -f "$FAKE_HOME_2/.gemini/config/skills/codex-collab/SKILL.md"
HOME="$FAKE_HOME_2" bash -s -- --uninstall < "$INSTALL_SH" >/dev/null
test ! -e "$FAKE_HOME_2/.local/bin/codex-run"
test ! -e "$FAKE_HOME_2/.gemini/config/skills/codex-collab"
echo "[PASS] install.sh piped remote-mode install & uninstall"

echo "ALL TESTS PASSED"
