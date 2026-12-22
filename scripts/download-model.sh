#!/usr/bin/env bash
# Download the model and the draft (14.3 GB) and verify SHA-256. Text only: never downloads an mmproj.
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
if ! command -v hf >/dev/null; then
  [ -x "$MUSE_HOME/.venv/bin/hf" ] || { python3 -m venv "$MUSE_HOME/.venv"; "$MUSE_HOME/.venv/bin/pip" install -q -U huggingface_hub hf_xet; }
  PATH="$MUSE_HOME/.venv/bin:$PATH"
fi
DEST="${GSQ_MODELS:-$MUSE_HOME/models/gsq-rco}"; mkdir -p "$DEST"
hf download ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF \
  Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf --local-dir "$DEST"
cd "$DEST"
# Hashes published by Hugging Face for the files measured in DETAIL.md (2026-12-22).
sha256sum -c - <<'EOF'
744d7b43e7b256047920671588dc3e6ad6fb23b99f5cc68e512cfc856c620762  Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf
c3e5501f312c505bd77debe4094e45a192aa7b06ec0d7e3a7a3ce0492b15d076  dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf
EOF
echo "models OK in $DEST"
