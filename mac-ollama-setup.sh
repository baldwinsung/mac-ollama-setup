#!/bin/sh
# mac-ollama-setup -- run local AI models on a Mac with Ollama, as a service.
#
# Installs a pinned, checksum-verified Ollama, starts it at boot, and downloads
# models that fit this Mac's memory. No Homebrew. Safe to re-run.
#
#   sh mac-ollama-setup.sh              this Mac only (listens on 127.0.0.1)
#   sh mac-ollama-setup.sh --lan        other machines may connect (no password!)
#   sh mac-ollama-setup.sh --local      back to this Mac only
#   --models "qwen3:8b gemma3:12b"      choose the models yourself
#   --context 32768                     context length in tokens (0 = Ollama's own)
#   --no-sleep | --keep-sleep           do not ask about sleep
#   --yes                               do not ask before replacing Ollama.app
#   --uninstall                         remove the service and app, keep models
#   --version, --help
#
# Behind a proxy, set https_proxy first; the service remembers it.
# https://github.com/baldwinsung/mac-ollama-setup  (MIT)
# Written by Claude (Anthropic) in Claude Code. Provided as is, without warranty:
# use at your own risk. Not affiliated with Apple or Ollama.
set -eu

VERSION=1.3.0
OLLAMA_VER=v0.40.22
SHA=5e6a73767627f0acf6df31e3b53382507d334ef070b7ddce8a21ab1c8508f14f
LABEL=internal.ollama.serve
PORT=11434
# oask (github.com/baldwinsung/oask), pinned: used to test the install
OASK_COMMIT=69046ccf113bd22aacbd7b11638925381a699aa3
OASK_SHA=b35583310a6c90ac2784e41b86277298ccdbd1e4d1ab51d2a9de32c02e2acd5b

main() {  # the whole script is read before anything runs (curl | sh)
  APPDIR=${MACOLLAMA_ROOT:-}/Applications
  PLIST=${MACOLLAMA_ROOT:-}/Library/LaunchDaemons/$LABEL.plist
  APP=$APPDIR/Ollama.app
  BIN=$APP/Contents/Resources/ollama
  B='' C='' G='' Y='' D='' X=''
  if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    B=$(printf '\033[1m') C=$(printf '\033[1;36m') G=$(printf '\033[1;32m')
    Y=$(printf '\033[1;33m') D=$(printf '\033[2m') X=$(printf '\033[0m')
  fi

  MODE='' MODELS='' CTX='' SLEEP=ask YES=0 UNINSTALL=0
  while [ $# -gt 0 ]; do
    case $1 in
      --lan) MODE=lan ;; --local) MODE=local ;;
      --models) [ $# -gt 1 ] || die "--models needs a list"; MODELS=$2; shift ;;
      --context) [ $# -gt 1 ] || die "--context needs a number"; CTX=$2; shift
        case $CTX in ''|*[!0-9]*) die "--context needs a number" ;; esac ;;
      --no-sleep) SLEEP=off ;; --keep-sleep) SLEEP=keep ;;
      --yes) YES=1 ;; --uninstall) UNINSTALL=1 ;;
      --version) echo "mac-ollama-setup $VERSION"; return 0 ;;
      -h|--help) echo "usage: mac-ollama-setup [--lan|--local] [--models \"a b\"] [--context N] [--no-sleep|--keep-sleep] [--yes] [--uninstall]"; return 0 ;;
      *) die "unknown option $1 (try --help)" ;;
    esac
    shift
  done

  [ "$(uname -s)" = Darwin ] || die "macOS only"
  [ "$(id -u)" != 0 ] || die "run as your normal user, not root (it calls sudo itself)"

  if [ $UNINSTALL = 1 ]; then
    step "Removing the service and Ollama.app"
    sudo launchctl bootout "system/$LABEL" 2>/dev/null || true
    sudo rm -f "$PLIST"
    rm -rf "$APP"
    ok "removed. Models are still in ~/.ollama (rm -rf ~/.ollama to free the space)."
    return 0
  fi

  # a re-run keeps how the service was set up, unless told otherwise
  if [ -z "$MODE" ]; then
    MODE=local
    if grep -q '<string>0\.0\.0\.0:' "$PLIST" 2>/dev/null; then MODE=lan; fi
  fi
  HOST=127.0.0.1; [ $MODE = local ] || HOST=0.0.0.0
  PROXY=${https_proxy:-${HTTPS_PROXY:-}}
  if [ -z "$PROXY" ] && [ -f "$PLIST" ]; then
    PROXY=$(sed -n 's/.*<key>HTTPS_PROXY<\/key><string>\([^<]*\)<\/string>.*/\1/p' "$PLIST")
  fi

  mem=$(( $(sysctl -n hw.memsize) / 1073741824 ))
  # Ollama's own default can be only 4096 tokens, too few for coding tools, which
  # cannot ask for more. A re-run keeps the value already set.
  if [ -z "$CTX" ] && [ -f "$PLIST" ]; then
    CTX=$(sed -n 's/.*<key>OLLAMA_CONTEXT_LENGTH<\/key><string>\([0-9]*\)<\/string>.*/\1/p' "$PLIST")
  fi
  if [ -z "$CTX" ]; then
    CTX=0; [ "$mem" -lt 16 ] || CTX=32768
  fi
  if [ -z "$MODELS" ]; then
    if [ "$mem" -ge 32 ]; then MODELS="qwen3:14b gemma3:27b"
    elif [ "$mem" -ge 16 ]; then MODELS="qwen3:8b"
    else MODELS="qwen3:4b"; fi
  fi

  printf '\n  %smac-ollama-setup%s  %sOllama %s · %s GB memory%s\n' "$B" "$X" "$D" "$OLLAMA_VER" "$mem" "$X"
  printf '  %sModels%s  %s\n' "$C" "$X" "$MODELS"
  [ "$CTX" = 0 ] || printf '  %sContext%s %s tokens\n' "$C" "$X" "$CTX"
  if [ $MODE = lan ]; then
    printf '  %sListens%s %son the network, port %s: Ollama has no password, so anyone%s\n' "$C" "$X" "$Y" "$PORT" "$X"
    printf '          %swho can reach this Mac can use it.%s\n' "$Y" "$X"
  else
    printf '  %sListens%s this Mac only (127.0.0.1:%s)\n' "$C" "$X" "$PORT"
  fi

  if [ -d "$APP" ] && [ ! -f "$PLIST" ] && [ $YES = 0 ]; then
    ask "Ollama.app is already installed. Replace it with $OLLAMA_VER? [y/N] " ||
      die "nothing changed (use --yes to replace it)"
    case $REPLY in [Yy]*) ;; *) die "nothing changed" ;; esac
  fi

  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

  step "Downloading Ollama $OLLAMA_VER"
  curl -fL --progress-bar -o "$tmp/o.zip" \
    "https://github.com/ollama/ollama/releases/download/$OLLAMA_VER/Ollama-darwin.zip" ||
    die "download failed (behind a proxy? set https_proxy and run again)"
  echo "$SHA  $tmp/o.zip" | shasum -a 256 -c - >/dev/null || die "checksum does not match"
  ditto -x -k "$tmp/o.zip" "$tmp/x"
  codesign --verify --deep --strict "$tmp/x/Ollama.app" || die "signature check failed"
  ok "checksum and signature verified"

  step "Installing the service (sudo password)"
  me=$(id -un)
  extra=''
  [ -z "$PROXY" ] || extra="    <key>HTTPS_PROXY</key><string>$PROXY</string>
    <key>NO_PROXY</key><string>localhost,127.0.0.1</string>"
  # A LaunchDaemon, not a LaunchAgent: it can be loaded over ssh and runs after
  # a reboot with nobody logged in. It runs as this user, models in ~/.ollama.
  cat > "$tmp/$LABEL.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>UserName</key><string>$me</string>
  <key>ProgramArguments</key><array><string>$BIN</string><string>serve</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>HOME</key><string>$HOME</string>
    <key>OLLAMA_HOST</key><string>$HOST:$PORT</string>
    <key>OLLAMA_CONTEXT_LENGTH</key><string>$CTX</string>
$extra
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/ollama-serve.log</string>
</dict></plist>
P
  sudo launchctl bootout "system/$LABEL" 2>/dev/null || true
  rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
  rm -rf "$APP"
  ditto "$tmp/x/Ollama.app" "$APP"
  sudo install -o root -g wheel -m 644 "$tmp/$LABEL.plist" "$PLIST"
  sudo launchctl bootstrap system "$PLIST"

  i=0
  until curl -fs --noproxy '*' "http://127.0.0.1:$PORT/api/version" >/dev/null; do
    i=$((i+1)); [ $i -lt 30 ] || die "the server did not start; see ~/Library/Logs/ollama-serve.log"
    sleep 1
  done
  ok "running, and starts at boot"

  step "Downloading models"
  for m in $MODELS; do OLLAMA_HOST=127.0.0.1:$PORT "$BIN" pull "$m"; done

  if [ $SLEEP = ask ]; then
    SLEEP=keep
    if ask "Stop this Mac sleeping, so the models stay reachable? [y/N] "; then
      case $REPLY in [Yy]*) SLEEP=off ;; esac
    fi
  fi
  if [ $SLEEP = off ]; then
    sudo pmset -a sleep 0 autorestart 1
    ok "never sleeps, restarts after a power cut"
  fi

  step "Testing"
  test_server
}

# fetch oask into ~/bin and let it check the server; without Python, ask Ollama
# directly. A failure here does not undo the install.
test_server() {
  first=${MODELS%% *}
  url=http://127.0.0.1:$PORT
  if xcode-select -p >/dev/null 2>&1 &&
     curl -fsSL -o "$tmp/oask" "https://raw.githubusercontent.com/baldwinsung/oask/$OASK_COMMIT/oask" &&
     echo "$OASK_SHA  $tmp/oask" | shasum -a 256 -c - >/dev/null; then
    mkdir -p "$HOME/bin"
    cp "$tmp/oask" "$HOME/bin/oask"; chmod +x "$HOME/bin/oask"
    "$HOME/bin/oask" --url "$url" --model "$first" --test || die "installed, but the test failed"
    printf '\n  %sDone.%s Try it:  ~/bin/oask "what is a VLAN?"\n\n' "$G" "$X"
  else
    OLLAMA_HOST=127.0.0.1:$PORT "$BIN" run "$first" "Reply with one word: ready." ||
      die "installed, but the test failed"
    echo "  (oask not installed: it needs Python 3, from xcode-select --install)"
    printf '\n  %sDone.%s Try it:  %s run %s\n\n' "$G" "$X" "$BIN" "$first"
  fi
}

step() { printf '\n  %s==%s %s\n' "$C" "$X" "$1"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$X" "$1"; }
die()  { echo "mac-ollama-setup: $1" >&2; exit 1; }
# stdin is the script itself under curl | sh, so questions go to the terminal
ask() {
  REPLY=''
  { printf '  %s' "$1" > /dev/tty && read -r REPLY < /dev/tty; } 2>/dev/null
}

main "$@"
