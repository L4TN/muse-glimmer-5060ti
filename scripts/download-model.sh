#!/usr/bin/env bash
# Download the model and the draft (14.5 GB) and verify SHA-256. Text only: never downloads an mmproj.
#   scripts/download-model.sh           # GSQ-RCO IQ3_XXS + draft, for Betelgeuse (the default engine)
#   scripts/download-model.sh stq30     # STQ 3.0 bpw pack for Basalt, 14.9 GB
#   scripts/download-model.sh stq25     # STQ 2.5 bpw pack for Basalt, 13.3 GB: more context, lower quality
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
if ! command -v hf >/dev/null; then
  [ -x "$MUSE_HOME/.venv/bin/hf" ] || { python3 -m venv "$MUSE_HOME/.venv"; "$MUSE_HOME/.venv/bin/pip" install -q -U huggingface_hub hf_xet; }
  PATH="$MUSE_HOME/.venv/bin:$PATH"
fi
case "${1:-gsq}" in
  gsq) ;;
  stq30|stq25)
    repo=florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt
    file=Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt
    [ "$1" = stq25 ] && file=Muse-Glimmer-1.5-30B-STQ-2.50bpw-Attn3.00.basalt
    dest="$MUSE_HOME/models/basalt"; mkdir -p "$dest"
    hf download "$repo" "$file" --local-dir "$dest"
    want=$(curl -fsSL "https://huggingface.co/api/models/$repo/tree/main" \
      | python3 -c "import sys,json;p=sys.argv[1];print(next(f['lfs']['oid'] for f in json.load(sys.stdin) if f['path']==p))" "$file")
    echo "$want  $dest/$file" | sha256sum -c -
    echo "$1 OK in $dest"; exit 0 ;;
  *) echo "unknown option $1 (stq30 | stq25)" >&2; exit 2 ;;
esac
DEST="${GSQ_MODELS:-$MUSE_HOME/models/gsq-rco}"; mkdir -p "$DEST"
# Pinned revision: ISTA-DASLab replaced the draft on 2026-12-23 under the same file name.
GSQ_REVISION=910b6e20c9764098ef08b708df2e2be98a3c8394
hf download ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF --revision "$GSQ_REVISION" \
  Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf --local-dir "$DEST"
cd "$DEST"
# Hashes published by Hugging Face for the files measured in DETAIL.md (draft of 2026-12-23).
sha256sum -c - <<'EOF'
744d7b43e7b256047920671588dc3e6ad6fb23b99f5cc68e512cfc856c620762  Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf
0293c28e24edb27727b0609e0bcf26a19dc1b9b3d19bdf5f34274e08a0be1745  dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf
EOF
echo "models OK in $DEST"
