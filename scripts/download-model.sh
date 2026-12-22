#!/usr/bin/env bash
# Download the model for one profile and verify SHA-256. Text only: never downloads an mmproj.
#   ./scripts/download-model.sh            # gsq (default): GSQ-RCO IQ3_XXS + DFlash-2 draft, 14.3 GB
#   ./scripts/download-model.sh glimmer    # FQ4-G256 + DFlash "mix" draft for the Glimmer profile, 15.5 GB
set -euo pipefail
PROFILE="${1:-gsq}"
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
if ! command -v hf >/dev/null; then
  [ -x "$MUSE_HOME/.venv/bin/hf" ] || { python3 -m venv "$MUSE_HOME/.venv"; "$MUSE_HOME/.venv/bin/pip" install -q -U huggingface_hub hf_xet; }
  PATH="$MUSE_HOME/.venv/bin:$PATH"
fi
case "$PROFILE" in
  gsq)
    DEST="${GSQ_MODELS:-$MUSE_HOME/models/gsq-rco}"; mkdir -p "$DEST"
    hf download ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF \
      Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf --local-dir "$DEST"
    cd "$DEST"
    # Hashes published by Hugging Face for the files measured in RESULTS.md (2026-12-22).
    sha256sum -c - <<'EOF'
744d7b43e7b256047920671588dc3e6ad6fb23b99f5cc68e512cfc856c620762  Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf
c3e5501f312c505bd77debe4094e45a192aa7b06ec0d7e3a7a3ce0492b15d076  dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf
EOF
    ;;
  glimmer)
    DEST="${MUSE_MODELS:-$MUSE_HOME/models/betelgeuse}"; mkdir -p "$DEST"
    hf download Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF \
      Muse-Glimmer-1.5-30B-FQ4-G256.gguf drafts/Muse-Glimmer-DFlash-mix.gguf SHA256SUMS --local-dir "$DEST"
    cd "$DEST"
    grep -E 'FQ4-G256.gguf|DFlash-mix.gguf' SHA256SUMS | sha256sum -c -
    ;;
  *) echo "usage: download-model.sh [gsq|glimmer]" >&2; exit 2 ;;
esac
echo "models OK in $DEST"
