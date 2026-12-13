#!/usr/bin/env bash
set -uo pipefail

# test/test_bash.sh - Automated test suite for llm_ask, llm_cmd.sh, and llm_init_bash.sh
#
# Usage:
#   ./test/test_bash.sh          # Run all 10 tests offline using a local mock API server
#   ./test/test_bash.sh --live   # Use live ANTHROPIC_* env vars for normal API tests

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LLM_ASK="$REPO_ROOT/llm_ask"
LLM_CMD="$REPO_ROOT/llm_cmd.sh"
LLM_INIT_BASH="$REPO_ROOT/llm_init_bash.sh"

LIVE_MODE=0
case "${1:-}" in
    "") ;;
    --live) LIVE_MODE=1 ;;
    -h|--help)
        sed -n '3,7p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    *)
        printf 'Usage: %s [--live]\n' "$0" >&2
        exit 1
        ;;
esac

for dep in bash curl jq python3; do
    if ! command -v "$dep" >/dev/null 2>&1; then
        printf 'Missing required dependency: %s\n' "$dep" >&2
        exit 1
    fi
done

TMP_DIR="$(mktemp -d)"
MOCK_PID=""
MOCK_PORT=""
MOCK_LOG="$TMP_DIR/requests.jsonl"
MOCK_PORT_FILE="$TMP_DIR/mock.port"

cleanup() {
    if [[ -n "$MOCK_PID" ]]; then
        kill "$MOCK_PID" >/dev/null 2>&1 || true
        wait "$MOCK_PID" >/dev/null 2>&1 || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

start_mock_server() {
    python3 - "$MOCK_PORT_FILE" "$MOCK_LOG" <<'PY' &
import http.server
import json
import sys

port_file = sys.argv[1]
log_file = sys.argv[2]

class MockHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length).decode("utf-8")
        payload = json.loads(raw)

        entry = {
            "path": self.path,
            "headers": {k.lower(): v for k, v in self.headers.items()},
            "payload": payload,
        }
        with open(log_file, "a", encoding="utf-8") as fh:
            fh.write(json.dumps(entry) + "\n")

        if self.path != "/v1/messages":
            self._send_json(404, {"error": {"type": "not_found_error", "message": "not found"}})
            return

        user_content = payload.get("messages", [{}])[0].get("content", "")
        system_prompt = payload.get("system", "")

        # Trigger deterministic error responses when requested
        if "__FORCE_HTTP_401__" in user_content:
            self._send_json(401, {
                "type": "error",
                "error": {"type": "authentication_error", "message": "invalid x-api-key"},
            })
            return

        if "__FORCE_EMPTY__" in user_content:
            self._send_json(200, {"id": "msg_empty", "type": "message", "content": []})
            return

        if "__FORCE_REFUSAL__" in user_content:
            text = "# Ambiguous request: please specify target directory"
        elif "__FORCE_FENCED__" in user_content:
            text = "```bash\nls -la\n```"
        elif "capital of France" in user_content:
            text = "Paris"
        elif "ONE bash shell command" in system_prompt:
            text = "ls -la"
        else:
            text = "Mock answer"

        self._send_json(200, {
            "id": "msg_mock_123",
            "type": "message",
            "role": "assistant",
            "model": payload.get("model", ""),
            "content": [{"type": "text", "text": text}],
        })

    def _send_json(self, status, body):
        data = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MockHandler)
with open(port_file, "w", encoding="utf-8") as fh:
    fh.write(str(server.server_address[1]))
server.serve_forever()
PY
    MOCK_PID=$!

    local tries=0
    while [[ ! -s "$MOCK_PORT_FILE" ]]; do
        tries=$((tries + 1))
        if [[ "$tries" -gt 50 ]]; then
            printf 'Timed out waiting for mock HTTP server\n' >&2
            exit 1
        fi
        sleep 0.05
    done
    MOCK_PORT="$(cat "$MOCK_PORT_FILE")"
}

start_mock_server
MOCK_URL="http://127.0.0.1:${MOCK_PORT}"

PASS_COUNT=0
FAIL_COUNT=0
LAST_RC=0
LAST_OUT=""
LAST_ERR=""
LAST_CMD=""

run_capture() {
    local out_file="$TMP_DIR/stdout"
    local err_file="$TMP_DIR/stderr"
    if "$@" >"$out_file" 2>"$err_file"; then
        LAST_RC=0
    else
        LAST_RC=$?
    fi
    LAST_OUT="$(cat "$out_file")"
    LAST_ERR="$(cat "$err_file")"
}

print_field() {
    local label="$1" text="$2"
    if [[ -z "$text" ]]; then
        printf '%s:\n' "$label"
    elif [[ "$text" != *$'\n'* ]]; then
        printf '%s: %s\n' "$label" "$text"
    else
        printf '%s:\n' "$label"
        while IFS= read -r line; do
            printf '  %s\n' "$line"
        done <<< "$text"
    fi
}

print_test_result() {
    local title="$1" status="$2" reason="${3:-}"
    local sep='--------------------------------------------------------------------------------'
    printf '%s\n' "$sep"
    printf '%s\n' "$title"
    printf '%s\n' "$sep"
    printf 'CMD: %s\n' "$LAST_CMD"
    print_field "STD_ERR" "$LAST_ERR"
    print_field "STD_OUT" "$LAST_OUT"
    printf 'EXIT_CODE: %s\n' "$LAST_RC"
    if [[ "$status" == "PASSED" ]]; then
        printf 'PASSED\n\n'
    else
        printf 'FAILED (%s)\n\n' "$reason"
    fi
}

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    print_test_result "$1" "PASSED"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    print_test_result "$1" "FAILED" "$2" >&2
}

assert_eq() {
    local actual="$1" expected="$2" msg="$3"
    if [[ "$actual" != "$expected" ]]; then
        printf '%s (expected=%q, actual=%q)' "$msg" "$expected" "$actual"
        return 1
    fi
}

assert_contains() {
    local haystack="$1" needle="$2" msg="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        printf '%s (missing %q)' "$msg" "$needle"
        return 1
    fi
}

# Preserve live auth env if --live was passed
ORIG_API_KEY="${ANTHROPIC_API_KEY:-}"
ORIG_AUTH_TOKEN="${ANTHROPIC_AUTH_TOKEN:-}"

if [[ "$LIVE_MODE" -eq 1 && -z "$ORIG_API_KEY" && -z "$ORIG_AUTH_TOKEN" ]]; then
    printf 'Error: --live requires ANTHROPIC_API_KEY or ANTHROPIC_AUTH_TOKEN to be set\n' >&2
    exit 1
fi

# -----------------------------------------------------------------------------
# Test 1: llm_ask with a normal question
# -----------------------------------------------------------------------------
t1_name="Test 1 - llm_ask with a normal question"
if [[ "$LIVE_MODE" -eq 1 ]]; then
    LAST_CMD='llm_ask "What is the capital of France? Reply with one word."'
    run_capture "$LLM_ASK" "What is the capital of France? Reply with one word."
else
    LAST_CMD='llm_ask "What is the capital of France?"'
    run_capture env -u ANTHROPIC_AUTH_TOKEN \
        ANTHROPIC_BASE_URL="$MOCK_URL" \
        ANTHROPIC_API_KEY="test-api-key" \
        "$LLM_ASK" "What is the capital of France?"
fi
if err="$(
    assert_eq "$LAST_RC" "0" "exit code" &&
    assert_contains "$LAST_ERR" "Asking " "stderr status" &&
    { [[ "$LIVE_MODE" -eq 1 && -n "$LAST_OUT" ]] || assert_contains "$LAST_OUT" "Paris" "answer"; }
)"; then
    pass "$t1_name"
else
    fail "$t1_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 2: llm_ask without any question
# -----------------------------------------------------------------------------
t2_name="Test 2 - llm_ask without any question"
LAST_CMD='llm_ask'
run_capture env ANTHROPIC_BASE_URL="$MOCK_URL" ANTHROPIC_API_KEY="test-api-key" "$LLM_ASK"
if err="$(
    assert_eq "$LAST_RC" "1" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout should be empty" &&
    assert_contains "$LAST_ERR" "Usage: llm_ask" "usage on stderr"
)"; then
    pass "$t2_name"
else
    fail "$t2_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 3: llm_ask without the environment variables needed
# -----------------------------------------------------------------------------
t3_name="Test 3 - llm_ask without auth environment variables"
LAST_CMD='env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN llm_ask "What is 2+2?"'
run_capture env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN "$LLM_ASK" "What is 2+2?"
if err="$(
    assert_eq "$LAST_RC" "1" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout should be empty" &&
    assert_contains "$LAST_ERR" "set ANTHROPIC_API_KEY (or ANTHROPIC_AUTH_TOKEN)" "auth error on stderr"
)"; then
    pass "$t3_name"
else
    fail "$t3_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 4: llm_cmd.sh --help flag
# -----------------------------------------------------------------------------
t4_name="Test 4 - llm_cmd.sh --help shows usage on stdout"
LAST_CMD='llm_cmd.sh --help'
run_capture "$LLM_CMD" --help
if err="$(
    assert_eq "$LAST_RC" "0" "exit code" &&
    assert_contains "$LAST_OUT" "Usage: llm_cmd" "usage on stdout" &&
    assert_eq "$LAST_ERR" "" "stderr should be empty"
)"; then
    pass "$t4_name"
else
    fail "$t4_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 5: llm_cmd.sh without any arguments
# -----------------------------------------------------------------------------
t5_name="Test 5 - llm_cmd.sh without arguments fails with usage on stderr"
LAST_CMD='llm_cmd.sh'
run_capture "$LLM_CMD"
if err="$(
    assert_eq "$LAST_RC" "1" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout should be empty" &&
    assert_contains "$LAST_ERR" "Usage: llm_cmd" "usage on stderr"
)"; then
    pass "$t5_name"
else
    fail "$t5_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 6: llm_cmd.sh without required auth environment variables
# -----------------------------------------------------------------------------
t6_name="Test 6 - llm_cmd.sh without auth environment variables"
LAST_CMD='env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN llm_cmd.sh "list files"'
run_capture env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN "$LLM_CMD" "list files"
if err="$(
    assert_eq "$LAST_RC" "1" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout should be empty" &&
    assert_contains "$LAST_ERR" "set ANTHROPIC_API_KEY (or ANTHROPIC_AUTH_TOKEN)" "auth error on stderr"
)"; then
    pass "$t6_name"
else
    fail "$t6_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 7: llm_cmd.sh normal request, markdown-fence stripping, and context
# -----------------------------------------------------------------------------
t7_name="Test 7 - llm_cmd.sh normal request & markdown fence stripping"
: > "$MOCK_LOG"
if [[ "$LIVE_MODE" -eq 1 ]]; then
    LAST_CMD='llm_cmd.sh "list all files in the current directory including hidden ones"'
    run_capture "$LLM_CMD" "list all files in the current directory including hidden ones"
else
    LAST_CMD='llm_cmd.sh "__FORCE_FENCED__ list files in current directory"'
    run_capture env -u ANTHROPIC_AUTH_TOKEN \
        ANTHROPIC_BASE_URL="$MOCK_URL" \
        ANTHROPIC_API_KEY="test-api-key" \
        "$LLM_CMD" "__FORCE_FENCED__ list files in current directory"
fi
if err="$(
    assert_eq "$LAST_RC" "0" "exit code" &&
    assert_contains "$LAST_ERR" "Asking " "status on stderr" &&
    { [[ -n "$LAST_OUT" ]] || { printf 'stdout command should not be empty'; false; }; } &&
    { [[ "$LAST_OUT" != *'```'* ]] || { printf 'stdout still contains markdown fences'; false; }; } &&
    {
        if [[ "$LIVE_MODE" -eq 0 ]]; then
            assert_eq "$LAST_OUT" "ls -la" "stripped command" &&
            logged="$(cat "$MOCK_LOG")" &&
            assert_contains "$logged" "## pwd" "context includes pwd" &&
            assert_contains "$logged" "## git status" "context includes git status" &&
            assert_contains "$logged" '"x-api-key": "test-api-key"' "x-api-key header sent"
        fi
    }
)"; then
    pass "$t7_name"
else
    fail "$t7_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 8: llm_cmd.sh model refusal/clarification (# ...) goes only to stderr
# -----------------------------------------------------------------------------
t8_name="Test 8 - llm_cmd.sh '#' refusal prints to stderr and keeps stdout empty"
LAST_CMD='llm_cmd.sh "__FORCE_REFUSAL__ do the thing"'
run_capture env -u ANTHROPIC_AUTH_TOKEN \
    ANTHROPIC_BASE_URL="$MOCK_URL" \
    ANTHROPIC_API_KEY="test-api-key" \
    "$LLM_CMD" "__FORCE_REFUSAL__ do the thing"
if err="$(
    assert_eq "$LAST_RC" "0" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout must be empty on '#' refusal" &&
    assert_contains "$LAST_ERR" "# Ambiguous request" "refusal on stderr"
)"; then
    pass "$t8_name"
else
    fail "$t8_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 9: llm_cmd.sh Bearer auth, LLM_CMD_MODEL override, and API HTTP error
# -----------------------------------------------------------------------------
t9_name="Test 9 - llm_cmd.sh Bearer token, LLM_CMD_MODEL override, and HTTP error"
: > "$MOCK_LOG"
LAST_CMD='LLM_CMD_MODEL=custom-cmd-model llm_cmd.sh "__FORCE_HTTP_401__ show disk usage"'
run_capture env -u ANTHROPIC_API_KEY \
    ANTHROPIC_BASE_URL="$MOCK_URL" \
    ANTHROPIC_AUTH_TOKEN="bearer-secret-token" \
    LLM_CMD_MODEL="custom-cmd-model" \
    "$LLM_CMD" "__FORCE_HTTP_401__ show disk usage"
logged="$(cat "$MOCK_LOG")"
if err="$(
    assert_eq "$LAST_RC" "1" "exit code" &&
    assert_eq "$LAST_OUT" "" "stdout empty on API error" &&
    assert_contains "$LAST_ERR" "Asking custom-cmd-model..." "LLM_CMD_MODEL override used" &&
    assert_contains "$LAST_ERR" "API error (HTTP 401)" "HTTP status reported" &&
    assert_contains "$LAST_ERR" "invalid x-api-key" "JSON error message reported" &&
    assert_contains "$logged" '"authorization": "Bearer bearer-secret-token"' "Bearer header sent"
)"; then
    pass "$t9_name"
else
    fail "$t9_name" "$err"
fi

# -----------------------------------------------------------------------------
# Test 10: llm_init_bash.sh non-interactive guard, missing script, and callback
# -----------------------------------------------------------------------------
t10_name="Test 10 - llm_init_bash.sh guards and Readline insert callback"
LAST_CMD='bash -c "source llm_init_bash.sh; LLM_CMD_SCRIPT=./llm_cmd.sh; llm_cmd \"list files\""'
run_capture bash -c '
    source "$1"
    LLM_CMD_SCRIPT="$2"
    llm_cmd "list files"
' _ "$LLM_INIT_BASH" "$LLM_CMD"
err_non_interactive="$(
    assert_eq "$LAST_RC" "1" "non-interactive exit code" &&
    assert_contains "$LAST_ERR" "interactive Bash shell" "non-interactive stderr"
)" || true

if [[ -z "$err_non_interactive" ]]; then
    LAST_CMD='bash -c "source llm_init_bash.sh; LLM_CMD_SCRIPT=/nonexistent/llm_cmd.sh; llm_cmd \"list files\""'
    run_capture bash -c '
        source "$1"
        LLM_CMD_SCRIPT="/nonexistent/llm_cmd.sh"
        llm_cmd "list files"
    ' _ "$LLM_INIT_BASH"
    err_missing="$(
        assert_eq "$LAST_RC" "127" "missing script exit code" &&
        assert_contains "$LAST_ERR" "executable not found" "missing script stderr"
    )" || true
else
    err_missing="$err_non_interactive"
fi

if [[ -z "$err_missing" ]]; then
    LAST_CMD='bash -c "source llm_init_bash.sh; _LLM_CMD_PENDING=\"git status -sb\"; _llm_cmd_bash_insert"'
    run_capture bash -c '
        source "$1"
        _LLM_CMD_PENDING="git status -sb"
        _llm_cmd_bash_insert
        printf "%s|%s" "$READLINE_LINE" "$READLINE_POINT"
    ' _ "$LLM_INIT_BASH"
    err_callback="$(
        assert_eq "$LAST_RC" "0" "callback exit code" &&
        assert_eq "$LAST_OUT" "git status -sb|14" "READLINE_LINE and READLINE_POINT"
    )" || true
else
    err_callback="$err_missing"
fi

if [[ -z "$err_callback" ]]; then
    pass "$t10_name"
else
    fail "$t10_name" "$err_callback"
fi

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
TOTAL=$((PASS_COUNT + FAIL_COUNT))
printf '\nSummary: %d/%d tests passed\n' "$PASS_COUNT" "$TOTAL"
[[ "$FAIL_COUNT" -eq 0 ]]
