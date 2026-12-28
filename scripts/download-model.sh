#!/usr/bin/env bash
# Download the model and verify SHA-256. Text only: never downloads an mmproj.
#   scripts/download-model.sh           # STQ 3.0 bpw pack for Basalt (the default engine), 14.9 GB, draft included
#   scripts/download-model.sh gsq       # GSQ-RCO IQ3_XXS + draft for MUSE_ENGINE=betelgeuse, 14.5 GB
#   scripts/download-model.sh stq25     # STQ 2.5 bpw pack for Basalt, 13.3 GB: lower quality, not measured here
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
if ! command -v hf >/dev/null; then
  [ -x "$MUSE_HOME/.venv/bin/hf" ] || { python3 -m venv "$MUSE_HOME/.venv"; "$MUSE_HOME/.venv/bin/pip" install -q -U huggingface_hub hf_xet; }
  PATH="$MUSE_HOME/.venv/bin:$PATH"
fi
case "${1:-stq30}" in
  gsq) ;;
  stq30|stq25)
    # Pinned revision: the one measured in DETAIL.md.
    repo=florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt; rev=096ff30a3aaa20442b585d613026d3c4b778af8f
    file=Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt
    [ "${1:-}" = stq25 ] && file=Muse-Glimmer-1.5-30B-STQ-2.50bpw-Attn3.00.basalt
    dest="${MUSE_BASALT_MODELS:-$MUSE_HOME/models/basalt}"; mkdir -p "$dest"
    hf download "$repo" "$file" --revision "$rev" --local-dir "$dest"
    want=$(curl -fsSL "https://huggingface.co/api/models/$repo/tree/$rev" \
      | python3 -c "import sys,json;p=sys.argv[1];print(next(f['lfs']['oid'] for f in json.load(sys.stdin) if f['path']==p))" "$file")
    [ "$file" = Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt ] && want=5331df43e820378e271b54d5f964c0a4f6859ce45cc21c9a21c9a3fdf40182ed
    echo "$want  $dest/$file" | sha256sum -c -
    echo "model OK in $dest"; exit 0 ;;
  *) echo "unknown option $1 (stq30 | gsq | stq25)" >&2; exit 2 ;;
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
