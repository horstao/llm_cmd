# llm_cmd

Natural language to bash command, via the Claude API, with confirmation before running.

How to Use:
```bash
> llm_cmd "list the 5 largest files in this folder"
Asking claude-haiku-5-5...

find . -maxdepth 1 -type f -exec stat -f '%z %N' {} + | sort -rn | head -n 5

Press Enter to run, Ctrl+C to cancel 

```

# llm_ask

Ask a natural-language question and print the answer — no execution, just the LLM output.

How to Use:
```bash
> llm_ask "what is the capital of France?"
Asking claude-haiku-5-5...
Paris
```

## Why

Q: Why not just use Claude Code ?

A: This is a simple quick-and-dirty one-liner, without all the hassle to create and setup a claude-code project and with smaller token usage

## How it Works

It asks Claude to run bash commands, shows the suggested command, then **Enter** runs it and **Ctrl+C** cancels

It sends basic local info to help guide the LLM:
   - `pwd`
   - `uname -a`
   - `whoami`
   - `$SHELL` 
   - `ls -la`


## Environment variables

| Variable | Purpose |
|---|---|
| `ANTHROPIC_API_KEY` | API key |
| `ANTHROPIC_AUTH_TOKEN` | Alternative: Bearer token |
| `ANTHROPIC_BASE_URL` | Optional (default `https://api.anthropic.com`) |
| `LLM_CMD_MODEL` / `ANTHROPIC_MODEL` | Optional (default `claude-haiku-5-5`), for `llm_cmd` |
| `LLM_ASK_MODEL` | Optional (default `claude-haiku-5-5`), for `llm_ask` |

OBS: Works great with openrouter/free models

## Installation

### Homebrew (macOS/Linux)

Just copy llm_cmd and llm_ask to:
 - /usr/bin on Linux
 - /opt/homebrew/bin on Macs

