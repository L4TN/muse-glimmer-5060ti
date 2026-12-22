#!/usr/bin/env bash
# Install the Pi coding agent + Hugging Face's oppi extension and point Pi at the local Muse server.
# Pinned versions, everything under $HOME, no sudo. Safe to run again.
#   ./scripts/install-pi.sh
#   PI_THINKING=high ./scripts/install-pi.sh      # low | medium | high | xhigh (default)
# Needs curl, git, xz and python3 (all present after setup-wsl2-ubuntu.sh). x86-64 only.
set -euo pipefail

NODE_V=v24.24.0
NODE_SHA=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17   # linux-x64.tar.xz, from nodejs.org
PI_V=1.11.0
OPPI_REPO=https://github.com/huggingface/oppi
OPPI_REF=fc95d6dd989771d2e0c169e84b2699e84344f6af

export PI_THINKING="${PI_THINKING:-xhigh}"
export MUSE_URL="${MUSE_URL:-http://127.0.0.1:${MUSE_PORT:-18080}/v1}"
export MUSE_ALIAS="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
export MUSE_CTX="${MUSE_CTX:-262144}"
export PI_AGENT_DIR="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
NODE_DIR="$HOME/.local/node"
OPPI_DIR="${OPPI_DIR:-$HOME/tools/oppi}"

case "$PI_THINKING" in low|medium|high|xhigh) ;; *) echo "PI_THINKING must be low, medium, high or xhigh" >&2; exit 2 ;; esac
[ "$(uname -m)" = x86_64 ] || { echo "this script installs the x86-64 Node build only" >&2; exit 1; }

# 1) Node, from the official tarball with its SHA-256
if [ ! -x "$NODE_DIR/bin/node" ]; then
  tmp=$(mktemp -d)
  f=node-$NODE_V-linux-x64.tar.xz
  curl -fsSL -o "$tmp/$f" "https://nodejs.org/dist/$NODE_V/$f"
  echo "$NODE_SHA  $tmp/$f" | sha256sum -c -
  mkdir -p "$NODE_DIR"
  tar -xJf "$tmp/$f" -C "$NODE_DIR" --strip-components=1
  rm -rf "$tmp"
fi
export PATH="$NODE_DIR/bin:$PATH"

# 2) Pi
npm install -g --prefix "$NODE_DIR" --ignore-scripts --no-fund "@earendil-works/pi-coding-agent@$PI_V"
mkdir -p "$HOME/.local/bin"
for b in node npm pi; do
  dst="$HOME/.local/bin/$b"
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then echo "keeping existing $dst"; else ln -sfn "$NODE_DIR/bin/$b" "$dst"; fi
done

# 3) oppi, at a pinned commit
if [ ! -d "$OPPI_DIR/.git" ]; then
  git init -q "$OPPI_DIR"
  git -C "$OPPI_DIR" remote add origin "$OPPI_REPO"
fi
if [ "$(git -C "$OPPI_DIR" rev-parse -q --verify HEAD || true)" != "$OPPI_REF" ]; then
  git -C "$OPPI_DIR" fetch -q --depth 1 origin "$OPPI_REF"
  git -C "$OPPI_DIR" checkout -q FETCH_HEAD
fi

# 4) Provider and defaults. Other providers and settings are kept; old files are saved as *.bak
mkdir -p "$PI_AGENT_DIR"
python3 - <<'EOF'
import json, os, shutil

base = os.environ["PI_AGENT_DIR"]

def load(name):
    path = os.path.join(base, name)
    if not os.path.exists(path):
        return path, {}
    shutil.copy(path, path + ".bak")
    with open(path) as f:
        return path, json.load(f)

def save(path, data):
    with open(path, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")

path, models = load("models.json")
models.setdefault("$schema", "https://pi.dev/schemas/models.schema.json")
models.setdefault("providers", {})["muse"] = {
    "baseUrl": os.environ["MUSE_URL"],
    "api": "openai-completions",
    "apiKey": "local",
    "compat": {"supportsDeveloperRole": False, "supportsReasoningEffort": True, "maxTokensField": "max_tokens"},
    "models": [{
        "id": os.environ["MUSE_ALIAS"],
        "name": "Muse Glimmer 1.5 30B (local)",
        "reasoning": True,
        # the chat template accepts only these four levels
        "thinkingLevelMap": {"off": None, "minimal": None, "low": "low", "medium": "medium",
                             "high": "high", "xhigh": "xhigh", "max": None},
        "input": ["text"],
        "contextWindow": int(os.environ["MUSE_CTX"]),
        "maxTokens": 32768,
    }],
}
save(path, models)

path, settings = load("settings.json")
settings.setdefault("$schema", "https://pi.dev/schemas/settings.schema.json")
settings.setdefault("enableAnalytics", False)
settings.update(defaultProvider="muse", defaultModel=os.environ["MUSE_ALIAS"],
                defaultThinkingLevel=os.environ["PI_THINKING"])
save(path, settings)
EOF
pi install "$OPPI_DIR"

echo
echo "OK: pi $(pi --version 2>&1) + oppi ${OPPI_REF:0:7}, model $MUSE_ALIAS at $MUSE_URL, thinking $PI_THINKING."
curl -sf -m 5 "${MUSE_URL%/v1}/health" >/dev/null || echo "Muse is not answering yet: run ./scripts/start-muse.sh"
echo "Open a new shell, cd into your project and run: pi"
