#!/usr/bin/env bash
# Runs bel-server in the foreground inside Docker (used by muse.service; can also be run by hand).
# Settings come from $MUSE_HOME/muse.env (optional). Defaults = validated 256K agent profile.
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
[ -f "$MUSE_HOME/muse.env" ] && . "$MUSE_HOME/muse.env"

MUSE_IMAGE="${MUSE_IMAGE:-betelgeuse-glimmer:sm120}"
MUSE_MODELS="${MUSE_MODELS:-$MUSE_HOME/models/betelgeuse}"
MUSE_PORT="${MUSE_PORT:-18080}"
MUSE_CTX="${MUSE_CTX:-262144}"                       # agent profile: 4097..262144, INT8 BasinKV
MUSE_MODE="${MUSE_MODE:-agent}"                      # agent | da2 | base | solo | da
MUSE_DRAFT="${MUSE_DRAFT:-drafts/Muse-Glimmer-DFlash-mix.gguf}"
MUSE_ALIAS="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
MUSE_SAMPLING="${MUSE_SAMPLING:---temp 1.0 --top-p 0.95 --top-k 64}"
MUSE_EXTRA="${MUSE_EXTRA:-}"                         # e.g. --glimmer-trace
MUSE_MEM_LIMIT="${MUSE_MEM_LIMIT:-11g}"              # container RAM cap: an overrun kills the server, not the whole WSL VM

draft_args=()
[ "$MUSE_MODE" != "base" ] && [ "$MUSE_MODE" != "solo" ] && draft_args=(--glimmer-draft "/models/$MUSE_DRAFT")

docker rm -f muse >/dev/null 2>&1 || true
# shellcheck disable=SC2086
exec docker run --rm --name muse --gpus all --network host --ipc host --ulimit memlock=-1 \
  --memory "$MUSE_MEM_LIMIT" --memory-swap "$MUSE_MEM_LIMIT" \
  -v "$MUSE_MODELS:/models:ro" "$MUSE_IMAGE" \
  -m /models/Muse-Glimmer-1.5-30B-FQ4-G256.gguf \
  -c "$MUSE_CTX" --parallel 1 --host 127.0.0.1 --port "$MUSE_PORT" -a "$MUSE_ALIAS" \
  $MUSE_SAMPLING \
  --glimmer-mode "$MUSE_MODE" "${draft_args[@]}" $MUSE_EXTRA
