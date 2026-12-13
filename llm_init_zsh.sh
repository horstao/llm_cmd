#!/usr/bin/env zsh

###############################################################################
#
# LLM_CMD_INIT - Zsh integration
#
# Author: Horst Erdmann
#
###############################################################################

# Instructions:
# Add to ~/.zshrc:
#   source ~/Projects/llm_cmd/llm_init_zsh.sh

# Find llm_cmd.sh relative to this init file, even when sourced.
_llm_cmd_init_file="${${(%):-%N}:A}"
LLM_CMD_SCRIPT="${LLM_CMD_SCRIPT:-${_llm_cmd_init_file:h}/llm_cmd.sh}"

llm_cmd() {
    local cmd

    if [[ ! -x "$LLM_CMD_SCRIPT" ]]; then
        printf 'llm_cmd: executable not found: %s\n' "$LLM_CMD_SCRIPT" >&2
        return 127
    fi

    # The script writes the generated command to stdout and diagnostics to stderr.
    cmd="$("$LLM_CMD_SCRIPT" "$@")" || return $?

    [[ -n "$cmd" ]] || return 0

    # Zsh queues this text for the next interactive prompt; it does not execute it.
    printf '\n'
    print -z -r -- "$cmd"
}