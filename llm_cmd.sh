#!/usr/bin/env bash

###############################################################################
#
# llm_cmd.sh - Convert a natural-language request into one shell command.
#
# The shell integration files call this script directly. The user-facing
# command is the shell function named "llm_cmd".
#
# Author: Horst Erdmann
#
###############################################################################

# Stop on errors, unset variables, and failed pipes
set -euo pipefail

# Load environment variables
BASE_URL="${ANTHROPIC_BASE_URL:-https://api.anthropic.com}"
BASE_URL="${BASE_URL%/}"
MODEL="${LLM_CMD_MODEL:-${ANTHROPIC_MODEL:-claude-haiku-5-5}}"

# Prints an error message and exit
die() { printf 'llm_cmd: %s\n' "$*" >&2; exit 1; }

# Usage message
usage() {
  cat <<EOF
Usage: llm_cmd "what you want to do, in natural language"

Examples:
  llm_cmd "list the 5 largest files in this folder"
  llm_cmd "show what is using port 8080"

Options:
  -h, --help       show this help
  --init           print the shell functions that type the command onto your prompt
                   (add to ~/.bashrc or ~/.zshrc:  eval "\$(llm_cmd --init)")

Environment: ANTHROPIC_API_KEY (or ANTHROPIC_AUTH_TOKEN), ANTHROPIC_BASE_URL, LLM_CMD_MODEL
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  -v|--version) echo "llm-tools v1.26.12.13"; exit 0 ;;
  "") usage >&2; exit 1 ;;
esac

REQUEST="$*"

# Check Requirements
command -v curl >/dev/null 2>&1 || die "curl not found"
command -v jq   >/dev/null 2>&1 || die "jq not found"

if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
  AUTH_HEADER="x-api-key: $ANTHROPIC_API_KEY"
elif [ -n "${ANTHROPIC_AUTH_TOKEN:-}" ]; then
  AUTH_HEADER="Authorization: Bearer $ANTHROPIC_AUTH_TOKEN"
else
  die "set ANTHROPIC_API_KEY (or ANTHROPIC_AUTH_TOKEN)"
fi

get_git() {
  local out
  if out="$(GIT_OPTIONAL_LOCKS=0 git status --short --branch 2>/dev/null)"; then
    printf '%s\n' "$out" | sed '1s/^## /branch: /' | head -n 50
  else
    echo "No git"
  fi
}

# Build Prompt
gather_context() {
  echo "## pwd";        pwd
  echo "## uname -a";   uname -a
  if [ "$(uname -s)" = "Darwin" ]; then
    echo "## sw_vers";  sw_vers 2>/dev/null || true
  elif [ -r /etc/os-release ]; then
    echo "## distro";   ( . /etc/os-release; echo "${PRETTY_NAME:-unknown}" )
  fi
  echo "## whoami";     whoami
  echo "## SHELL";      echo "${SHELL:-unknown}"
  echo "## ls -la (first 50 lines)"
  ls -la 2>/dev/null | head -n 50 || true
  echo "## git status";     get_git
}

CONTEXT="$(gather_context)"

SYSTEM_PROMPT="$(cat <<'EOF'
You convert natural-language requests into ONE bash shell command.
Rules:
- Reply with ONLY the command. No markdown, no backticks, no explanations.
- Use tools compatible with the reported OS (macOS ships BSD utilities; Linux ships GNU).
- Prefer a single command or pipeline (&& and | are fine).
- If the request is impossible or too ambiguous, reply with ONE line starting with "# " explaining why.
- Never return destructive commands (rm -rf, dd, mkfs, truncating or overwriting files, etc.). Instead reply with: echo 'USE WITH CAUTION: <the command>' so the user can copy and paste the command if they really want to run it.
EOF
)"

USER_MSG="$(printf 'System context:\n%s\n\nRequest: %s\n' "$CONTEXT" "$REQUEST")"

PAYLOAD="$(jq -n \
  --arg model "$MODEL" \
  --arg system "$SYSTEM_PROMPT" \
  --arg user "$USER_MSG" \
  '{model:$model, max_tokens:1024, system:$system,
    messages:[{role:"user", content:$user}]}')"

# Call the API
# Headers are passed via stdin (-K -) so the key never shows up in `ps`.
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
printf '%s' "$PAYLOAD" > "$TMP"

printf 'Asking %s...\n' "$MODEL" >&2

RESPONSE="$(curl -sS --max-time 30 -w '\n%{http_code}' -K - \
  --data-binary "@$TMP" "$BASE_URL/v1/messages" <<EOF
header = "content-type: application/json"
header = "anthropic-version: 2023-06-01"
header = "$AUTH_HEADER"
EOF
)" || die "could not reach the API"

rm -f "$TMP"

HTTP_CODE="${RESPONSE##*$'\n'}"
BODY="${RESPONSE%$'\n'*}"

if [ "$HTTP_CODE" -lt 200 ] || [ "$HTTP_CODE" -ge 300 ]; then
  ERR_TYPE="$(printf '%s' "$BODY" | jq -r '.error.type // empty' 2>/dev/null || true)"
  ERR_MSG="$(printf '%s' "$BODY" | jq -r '.error.message // empty' 2>/dev/null || true)"
  printf 'llm_cmd: API error (HTTP %s)\n' "$HTTP_CODE" >&2
  if [ -n "$ERR_MSG" ]; then
    printf '  type:    %s\n  message: %s\n' "${ERR_TYPE:-unknown}" "$ERR_MSG" >&2
  else
    # not the usual JSON error shape: show the raw response body
    printf '  response body:\n%s\n' "$BODY" >&2
  fi
  exit 1
fi

CMD="$(printf '%s' "$BODY" | jq -r '[.content[]? | select(.type=="text") | .text] | join("")')"
# strip markdown fences and blank lines in case the model adds them
CMD="$(printf '%s\n' "$CMD" | sed -e '/^[[:space:]]*```/d' -e '/^[[:space:]]*$/d')"

[ -n "$CMD" ] || die "the API returned no command"

# the model declined or asked for clarification: show it, print nothing to stdout
case "$CMD" in
  "#"*) printf '%s\n' "$CMD" >&2; exit 0 ;;
esac

# Contract: stdout contains ONLY the command.
printf '%s\n' "$CMD"