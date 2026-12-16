<p align="center">
  <img src="screenshots/banner.png" alt="mac-ollama-setup: local AI on your Mac, as a service" width="100%">
</p>

<p align="center">
  <b>Local AI on your Mac, as a service.</b><br>
  Installs Ollama, starts it at boot, and downloads models that fit your memory, in one command.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white">
  <img alt="sh" src="https://img.shields.io/badge/shell-sh-4EAA25?logo=gnubash&logoColor=white">
  <img alt="No Homebrew" src="https://img.shields.io/badge/homebrew-not%20needed-brightgreen">
  <img alt="Checksum verified" src="https://img.shields.io/badge/download-sha256%20verified-blue">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-yellow">
  <a href="https://claude.com/claude-code"><img alt="Built with Claude Code" src="https://img.shields.io/badge/built%20with-Claude%20Code-D97757?logo=claude&logoColor=white"></a>
</p>

```sh
curl -fsSL https://raw.githubusercontent.com/baldwinsung/mac-ollama-setup/main/mac-ollama-setup.sh | sh
```

<p align="center">
  <img src="screenshots/mac-ollama-setup.png" width="760" alt="mac-ollama-setup output">
</p>

<p align="center"><sub>Illustration with download progress trimmed.</sub></p>

## What it does

1. Downloads a pinned Ollama release and checks its sha256 and code signature.
2. Puts `Ollama.app` in `/Applications`.
3. Adds a system service, so Ollama runs after a reboot with nobody logged in, and you can set it up over SSH.
4. Downloads models that fit your memory.
5. Asks whether the Mac should stop sleeping.
6. Installs [oask](https://github.com/baldwinsung/oask) in `~/bin` and uses it to test the server (needs Python 3; otherwise it tests with `ollama run`).

| Memory | Models | Download |
|---|---|---|
| under 16 GB | `qwen3:4b` | about 2.5 GB |
| 16 GB | `qwen3:8b` | about 5 GB |
| 32 GB and up | `qwen3:14b`, `gemma3:27b` | about 27 GB |

On an M4 Mac mini with 16 GB, `qwen3:8b` ran at about 20 tokens/s (`gemma3:12b` managed 13, so it is not installed by default).

## Options

| Option | What it does |
|---|---|
| *(none)* | only this Mac can connect (`127.0.0.1:11434`) |
| `--lan` | other machines on your network can connect |
| `--local` | back to this Mac only |
| `--models "a b"` | pick the models |
| `--context N` | context length in tokens (default 32768 with 16 GB or more; `0` leaves it to Ollama) |
| `--no-sleep` / `--keep-sleep` | answer the sleep question in advance |
| `--yes` | replace an existing `Ollama.app` without asking |
| `--uninstall` | remove the service and app (models stay in `~/.ollama`) |

With `curl | sh`, put options after `sh -s --`, for example `| sh -s -- --lan`.

A re-run keeps your `--lan`, `--context` and proxy settings.

A longer context uses more memory: `qwen3:8b` at 32768 takes about 10 GB.

## Before you use `--lan`

> [!WARNING]
> Ollama has **no password**. Anyone who can reach the port can use your models and manage them. Use it only on a network you trust, never one exposed to the internet, and ideally let your firewall allow just the machines that need it.

From another machine:

```sh
curl http://your-mac.local:11434/api/generate \
  -d '{"model":"qwen3:8b","prompt":"What is a VLAN?","stream":false}'
```

## Good to know

- Behind a proxy, `export https_proxy=...` first. The service remembers it.
- If you already use the Ollama desktop app, this replaces it and asks first. Do not run both.
- The Ollama version is pinned in the script; a new release of this repo moves it.

## See also

[mac-info](https://github.com/baldwinsung/mac-info) · [mac-wut](https://github.com/baldwinsung/mac-wut) · [oask](https://github.com/baldwinsung/oask)

## Disclaimer

Written by Claude (Anthropic) in Claude Code. Provided as is, without warranty: use at your own risk. Not affiliated with Apple or Ollama.

## License

[MIT](LICENSE)
