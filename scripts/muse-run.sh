#!/usr/bin/env bash
# Runs the Muse server in the foreground inside Docker (used by muse.service; can also be run by hand).
# Default: Basalt with the STQ 3.0 bpw pack, 256K context (scripts/basalt-run.sh).
# MUSE_ENGINE=betelgeuse: bel-server with GSQ-RCO IQ3_XXS + DFlash-2 draft, 256K, about half the speed. See DETAIL.md.
# Settings come from $MUSE_HOME/muse.env (optional).
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
set -a                                               # basalt-run.sh reads these from the environment
# shellcheck source=/dev/null
[ -f "$MUSE_HOME/muse.env" ] && . "$MUSE_HOME/muse.env"
# shellcheck source=/dev/null
[ -n "${MUSE_OVERRIDE:-}" ] && . "$MUSE_OVERRIDE"    # bench/tune.py: settings of the candidate under test
set +a

if [ "${MUSE_ENGINE:-basalt}" = basalt ]; then
  export MUSE_HOME
  exec "$(cd "$(dirname "$0")" && pwd)/basalt-run.sh"
fi

MODELS="${GSQ_MODELS:-$MUSE_HOME/models/gsq-rco}"
MUSE_IMAGE="${MUSE_IMAGE:-betelgeuse-glimmer:sm120}"
MUSE_HOST="${MUSE_HOST:-127.0.0.1}"                  # 0.0.0.0 opens it to the network; there is no password by default
MUSE_PORT="${MUSE_PORT:-18080}"
MUSE_CTX="${MUSE_CTX:-262144}"
MUSE_ALIAS="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
MUSE_SAMPLING="${MUSE_SAMPLING:---temp 1.0 --top-p 0.95 --top-k 64}"
MUSE_EXTRA="${MUSE_EXTRA:-}"                         # extra bel-server flags
MUSE_MEM_LIMIT="${MUSE_MEM_LIMIT:-11g}"              # container RAM cap: an overrun kills the server, not the whole WSL VM

args=(-m "/models/${GSQ_FILE:-Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf}"
      -ngl all --fit off --load-mode none
      --spec-draft-model "/models/${GSQ_DRAFT:-dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf}" --spec-draft-ngl all
      --spec-type draft-dflash2 --spec-draft-n-max "${GSQ_NMAX:-15}"
      --spec-draft-sampling "${MUSE_DRAFT_SAMPLING:-probabilistic}"
      -fa on -ctk q8_0 -ctv q8_0 --cache-ram "${GSQ_CACHE_RAM:-2048}" --jinja)

# Copies runs of text that are already in the context (rewriting a file); the draft model covers the rest.
[ "${MUSE_COPY:-1}" = 1 ] && args+=(--spec-type ngram-mod --spec-ngram-mod-n-match 16 --spec-ngram-mod-n-min 8 --spec-ngram-mod-n-max 48)

# Speed settings that do not change the output quality; bench/tune.py measures them on your machine.
#   MUSE_COPY=0                        no copying from the context
#   MUSE_DRAFT_AUTO=0                  always draft GSQ_NMAX tokens, instead of 4 when few are accepted (needs our image)
#   MUSE_DRAFT_SAMPLING=greedy         a draft token counts only when it equals the sampled one
#   MUSE_DRAFT_PMIN=0.3                cut the draft at the first token the draft model gives less than 30%
#   MUSE_GRAPH_MIN_FREE=96             keep CUDA graphs on when less than 256 MiB of VRAM is free
[ -n "${MUSE_DRAFT_PMIN:-}" ] && args+=(--spec-draft-p-min "$MUSE_DRAFT_PMIN")
[ -n "${MUSE_GRAPH_MIN_FREE:-}" ] && args+=(--cuda-graph-min-free-mib "$MUSE_GRAPH_MIN_FREE")

docker rm -f muse >/dev/null 2>&1 || true
# shellcheck disable=SC2086
exec docker run --rm --name muse --gpus all --network host --ipc host --ulimit memlock=-1 \
  --memory "$MUSE_MEM_LIMIT" --memory-swap "$MUSE_MEM_LIMIT" \
  -e BEL_DRAFT_AUTO_COST="${MUSE_DRAFT_AUTO:-0.038}" -v "$MODELS:/models:ro" "$MUSE_IMAGE" \
  "${args[@]}" -c "$MUSE_CTX" --parallel 1 --host "$MUSE_HOST" --port "$MUSE_PORT" -a "$MUSE_ALIAS" \
  $MUSE_SAMPLING $MUSE_EXTRA
