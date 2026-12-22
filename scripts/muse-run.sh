#!/usr/bin/env bash
# Runs bel-server in the foreground inside Docker (used by muse.service; can also be run by hand).
# Settings come from $MUSE_HOME/muse.env (optional).
#   MUSE_PROFILE=gsq      (default) GSQ-RCO IQ3_XXS + DFlash-2, every weight in VRAM. Fastest on 16 GB, 256K context.
#   MUSE_PROFILE=glimmer  FQ4-G256 in Betelgeuse's Glimmer mode. Fits 12 GB, but needs system RAM and PCIe bandwidth.
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
[ -f "$MUSE_HOME/muse.env" ] && . "$MUSE_HOME/muse.env"

MUSE_PROFILE="${MUSE_PROFILE:-gsq}"
MUSE_IMAGE="${MUSE_IMAGE:-betelgeuse-glimmer:sm120}"
MUSE_HOST="${MUSE_HOST:-127.0.0.1}"                  # 0.0.0.0 opens it to the network; there is no password by default
MUSE_PORT="${MUSE_PORT:-18080}"
MUSE_CTX="${MUSE_CTX:-262144}"
MUSE_ALIAS="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
MUSE_SAMPLING="${MUSE_SAMPLING:---temp 1.0 --top-p 0.95 --top-k 64}"
MUSE_EXTRA="${MUSE_EXTRA:-}"                         # extra bel-server flags
MUSE_MEM_LIMIT="${MUSE_MEM_LIMIT:-11g}"              # container RAM cap: an overrun kills the server, not the whole WSL VM

case "$MUSE_PROFILE" in
  gsq)
    MODELS="${GSQ_MODELS:-$MUSE_HOME/models/gsq-rco}"
    args=(-m "/models/${GSQ_FILE:-Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf}"
          -ngl all --fit off --load-mode none
          --spec-draft-model /models/dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf --spec-draft-ngl all
          --spec-type draft-dflash2 --spec-draft-n-max "${GSQ_NMAX:-15}"
          -fa on -ctk q8_0 -ctv q8_0 --cache-ram "${GSQ_CACHE_RAM:-2048}" --jinja)
    ;;
  glimmer)
    MODELS="${MUSE_MODELS:-$MUSE_HOME/models/betelgeuse}"
    MUSE_MODE="${MUSE_MODE:-agent}"                  # agent | da2 | base | solo | da
    args=(-m /models/Muse-Glimmer-1.5-30B-FQ4-G256.gguf --glimmer-mode "$MUSE_MODE")
    [ "$MUSE_MODE" != "base" ] && [ "$MUSE_MODE" != "solo" ] && \
      args+=(--glimmer-draft "/models/${MUSE_DRAFT:-drafts/Muse-Glimmer-DFlash-mix.gguf}")
    ;;
  *) echo "unknown MUSE_PROFILE '$MUSE_PROFILE' (gsq | glimmer)" >&2; exit 2 ;;
esac

docker rm -f muse >/dev/null 2>&1 || true
# shellcheck disable=SC2086
exec docker run --rm --name muse --gpus all --network host --ipc host --ulimit memlock=-1 \
  --memory "$MUSE_MEM_LIMIT" --memory-swap "$MUSE_MEM_LIMIT" \
  -v "$MODELS:/models:ro" "$MUSE_IMAGE" \
  "${args[@]}" -c "$MUSE_CTX" --parallel 1 --host "$MUSE_HOST" --port "$MUSE_PORT" -a "$MUSE_ALIAS" \
  $MUSE_SAMPLING $MUSE_EXTRA
