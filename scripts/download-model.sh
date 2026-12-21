#!/usr/bin/env bash
# Download only the FQ4-G256 target and the DFlash-2 "mix" drafter (no mmproj exists in this repo; text only),
# then verify SHA-256 against the repository's SHA256SUMS.
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
DEST="${MUSE_MODELS:-$MUSE_HOME/models/betelgeuse}"
REPO_ID="Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF"
mkdir -p "$DEST"
if ! command -v hf >/dev/null; then
  [ -x "$MUSE_HOME/.venv/bin/hf" ] || { python3 -m venv "$MUSE_HOME/.venv"; "$MUSE_HOME/.venv/bin/pip" install -q -U huggingface_hub hf_xet; }
  PATH="$MUSE_HOME/.venv/bin:$PATH"
fi
hf download "$REPO_ID" Muse-Glimmer-1.5-30B-FQ4-G256.gguf drafts/Muse-Glimmer-DFlash-mix.gguf SHA256SUMS --local-dir "$DEST"
cd "$DEST"
grep -E 'FQ4-G256.gguf|DFlash-mix.gguf' SHA256SUMS | sha256sum -c -
echo "models OK in $DEST"
