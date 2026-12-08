#!/usr/bin/env bash

###############################################################################
#
# LLM_CMD_INIT - Bash integration
# Author: Horst Erdmann
#
###############################################################################

# Instructions:
# Add to ~/.bashrc:
#   source ~/Projects/llm_cmd/llm_init_bash.sh

# Find llm_cmd.sh relative to this init file, even when sourced.
_llm_cmd_init_file="${BASH_SOURCE[0]}"
LLM_CMD_SCRIPT="${LLM_CMD_SCRIPT:-$(cd -- "$(dirname -- "$_llm_cmd_init_file")" && pwd)/llm_cmd.sh}"

_llm_cmd_bash_insert() {
    READLINE_LINE="${_LLM_CMD_PENDING}"
    READLINE_POINT=${#READLINE_LINE}
}

llm_cmd() {
    local cmd
    local rc

    if [[ ! -x "$LLM_CMD_SCRIPT" ]]; then
        printf 'llm_cmd: executable not found: %s\n' "$LLM_CMD_SCRIPT" >&2
        return 127
    fi

    if [[ $- != *i* ]]; then
        printf 'llm_cmd: this function must be called from an interactive Bash shell\n' >&2
        return 1
    fi

    cmd="$("$LLM_CMD_SCRIPT" "$@")" || {
        rc=$?
        return "$rc"
    }

    [[ -n "$cmd" ]] || return 0

    _LLM_CMD_PENDING="$cmd"

    # Readline runs this callback when the terminal responds to the DSR request.
    bind -x '"\e[0n": _llm_cmd_bash_insert' || return 1

    # Request terminal status. The terminal response triggers the Readline callback.
    printf '\n'
    printf '\e[5n' > /dev/tty
}