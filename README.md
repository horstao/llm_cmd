# llm_cmd

Natural language to bash command, with confirmation before running.

Linux Instalation:
```bash
curl -fsSLO https://github.com/horstao/llm_cmd/raw/main/llm-cmd_latest.deb \
  && sudo apt install ./llm-cmd_latest.deb \
  && rm llm-cmd_latest.deb \
  && exec bash
```


How to Use:
```bash
> export ANTHROPIC_BASE_URL="https://openrouter.ai/api"
> export ANTHROPIC_AUTH_TOKEN="your-api-key-here"
> export ANTHROPIC_API_KEY=""
> export ANTHROPIC_DEFAULT_HAIKU_MODEL="openrouter/free"

> llm_cmd "list the 5 largest files in this folder"
Asking claude-haiku-5-5...

> find . -maxdepth 1 -type f -exec stat -f '%z %N' {} + | sort -rn | head -n 5 <YOU PRESS ENTER>

```

# llm_ask

Ask a natural-language question and print the answer — no execution, just the LLM output.

How to Use:
```bash
> llm_ask "How many world titles does Palmeiras have ?"
Asking claude-haiku-5-5...
Palmeiras has no world title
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
   - `git status`


## Environment variables

```bash
export ANTHROPIC_BASE_URL="https://openrouter.ai/api"
export ANTHROPIC_AUTH_TOKEN="your-api-key-here"
export ANTHROPIC_API_KEY=""
export ANTHROPIC_DEFAULT_HAIKU_MODEL="openrouter/free"
export ANTHROPIC_DEFAULT_OPUS_MODEL="openrouter/free"
export ANTHROPIC_DEFAULT_SONNET_MODEL="openrouter/free"
```


## Manual Installation

### Linux - Bash

1 - Copy llm_ask to /usr/bin

2 - Create `/usr/lib/llm_cmd` directory

3 - Copy these files to `/usr/lib/llm_cmd`:
   - llm_cmd.sh
   - llm_init_bash.sh

4 - Add this line to ~/.bashrc:
`source /usr/lib/llm_cmd/llm_init_bash.sh`

5 - Give correct permissions:
`chmod +x /usr/bin/llm_ask`
`chmod +x /usr/lib/llm_cmd/llm_cmd.sh`
`chmod +x /usr/lib/llm_cmd/llm_init_bash.sh`


### MacOS - Zsh

1 - Copy llm_ask to /usr/bin

2 - Create `/usr/lib/llm_cmd` directory

3 - Copy these files to `/usr/lib/llm_cmd`:
   - llm_cmd.sh
   - llm_init_bash.sh

4 - Add this line to ~/.zshrc:
`source /usr/lib/llm_cmd/llm_init_zsh.sh`

5 - Give correct permissions:
`chmod +x /usr/bin/llm_ask`
`chmod +x /usr/lib/llm_cmd/llm_cmd.sh`
`chmod +x /usr/lib/llm_cmd/llm_init_zsh.sh`

 
## Scripts

Run Unit-Tests:
```bash
bash test/test_bash.sh
```   

Create .deb Package:

```bash
bash scripts/build_deb.sh
```   


## Next Steps 
  - Fix and test Zsh support 
  - Add YOLO mode (no need for enter)
  - Improve harness with more info such as Docker, k8s and npm