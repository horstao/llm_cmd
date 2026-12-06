# llm_cmd

Natural language to bash command, via the Claude API, with confirmation before running.

How to Use:
```bash
> llm_cmd "list the 5 largest files in this folder"
Asking claude-haiku-5-5...

find . -maxdepth 1 -type f -exec stat -f '%z %N' {} + | sort -rn | head -n 5

Press Enter to run, Ctrl+C to cancel 

```

## How it Works

It asks Claude to run bash commands, shows the suggested command, then **Enter** runs it and **Ctrl+C** cancels

It sends basic local info to help guide the LLM:
   - `pwd`
   - `uname -a`
   - distro/`sw_vers`
   - `whoami`
   - `$SHELL` 
   - `ls -la`


## Environment variables

| Variable | Purpose |
|---|---|
| `ANTHROPIC_API_KEY` | API key |
| `ANTHROPIC_AUTH_TOKEN` | Alternative: Bearer token |
| `ANTHROPIC_BASE_URL` | Optional (default `https://api.anthropic.com`) |
| `LLM_CMD_MODEL` / `ANTHROPIC_MODEL` | Optional (default `claude-haiku-5-5`) |

## Installation

### Homebrew (macOS/Linux)

1. Create a `homebrew-tap` repository on GitHub and put `Formula/llm-cmd.rb` in it.
2. Create a `v0.1.0` release of this project and compute the hash:
   `curl -L <tarball-url> | shasum -a 256`
3. Update `url` and `sha256` in the formula. Users then install with:

```bash
brew tap YOUR_USERNAME/tap
brew install llm-cmd
```

### apt

Build the package: `./build-deb.sh` -> `build/llm-cmd_0.1.0_all.deb`

Direct install:

```bash
sudo apt-get install ./llm-cmd_0.1.0_all.deb
```

For a plain `sudo apt-get install llm-cmd` (no manual download), publish the `.deb` in an APT
repository (for example Cloudsmith, packagecloud, or GitHub Pages with `reprepro`) and have users
add that repository to their `sources.list`.

## Limitations

- Only tested for simple prompts
- Commands like `cd` run in a subshell and do not change your current shell.
- The file names from `ls -la` are sent to the API. Edit `gather_context` if that is sensitive.
