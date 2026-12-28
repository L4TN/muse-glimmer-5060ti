#!/usr/bin/env bash
# Runs Basalt for Muse Glimmer 1.5 30B in the foreground inside Docker. Called by scripts/muse-run.sh, which has
# already read muse.env.
# Writes $MUSE_HOME/basalt/basalt_config.json from the MUSE_* settings on every start, checks it, then serves it.
# The model is dense: Basalt refuses to start when the context does not fit in VRAM and says how much is missing.
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
MUSE_BASALT_MODELS="${MUSE_BASALT_MODELS:-$MUSE_HOME/models/basalt}"
export MUSE_HOST="${MUSE_HOST:-127.0.0.1}" MUSE_PORT="${MUSE_PORT:-18080}"
export MUSE_ALIAS="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
export MUSE_CTX="${MUSE_CTX:-262144}"
export MUSE_BASALT_KV="${MUSE_BASALT_KV:-int8}"             # int8 | nvfp4 (half the size, lossy) | fp16
export MUSE_VRAM_RESERVE="${MUSE_VRAM_RESERVE:-0}"          # MiB left free; 300 here pushed part of the KV to RAM and halved full-context speed
export MUSE_KV_RESIDENT="${MUSE_KV_RESIDENT:-auto}"         # auto: KV in VRAM, and only what does not fit goes to RAM
export MUSE_CONV_CACHE="${MUSE_CONV_CACHE:-3072}"           # MiB of RAM for parked conversations, so a side request does not force a full re-read; 0 = off
export MUSE_TEMP="${MUSE_TEMP:-1.0}" MUSE_TOP_P="${MUSE_TOP_P:-0.95}" MUSE_TOP_K="${MUSE_TOP_K:-64}"
MUSE_BASALT_IMAGE="${MUSE_BASALT_IMAGE:-basalt-muse:9890995}"  # docker/basalt/Dockerfile
MUSE_MEM_LIMIT="${MUSE_MEM_LIMIT:-11g}"
case "${MUSE_PACK:-stq30}" in
  stq30) MUSE_FILE=Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt ;;
  stq25) MUSE_FILE=Muse-Glimmer-1.5-30B-STQ-2.50bpw-Attn3.00.basalt ;;
  *) MUSE_FILE=$MUSE_PACK ;;
esac
export MUSE_FILE
[ -f "$MUSE_BASALT_MODELS/$MUSE_FILE" ] || { echo "missing $MUSE_BASALT_MODELS/$MUSE_FILE: run scripts/download-model.sh" >&2; exit 1; }

data="$MUSE_HOME/basalt"; mkdir -p "$data"
python3 - "$data/basalt_config.json" <<'PY'
import json, os, sys
e = os.environ
config = {
    "version": 2,
    "models": [{
        "model": "/models/" + e["MUSE_FILE"], "alias": e["MUSE_ALIAS"], "gpu": 0,
        "kv": e["MUSE_BASALT_KV"], "max-context": int(e["MUSE_CTX"]), "max-running": 1, "spec": 16,
        "vision": "off", "kv-resident": e["MUSE_KV_RESIDENT"], "vram-reserve-mib": int(e["MUSE_VRAM_RESERVE"]), "checkpoint-pool-mib": 1024,
        # short requests (titles, checks) are not parked, so they cannot push a long conversation out
        "conversation-cache-mib": int(e["MUSE_CONV_CACHE"]), "conversation-cache-slots": 8, "conversation-cache-min-tokens": 4096,
        "temperature": float(e["MUSE_TEMP"]), "top-p": float(e["MUSE_TOP_P"]), "top-k": int(e["MUSE_TOP_K"]),
    }],
    # 503 while loading: start-muse.sh takes a 200 as ready
    "server": {"host": e["MUSE_HOST"], "port": int(e["MUSE_PORT"]), "health-loading": "503"},
}
with open(sys.argv[1], "w") as f:
    json.dump(config, f, indent=2)
PY

run=(docker run --rm --gpus all --network host --ipc host --ulimit memlock=-1
     --memory "$MUSE_MEM_LIMIT" --memory-swap "$MUSE_MEM_LIMIT" --user "$(id -u):$(id -g)"
     -v "$MUSE_BASALT_MODELS:/models:ro" -v "$data:/data")
docker rm -f muse >/dev/null 2>&1 || true
"${run[@]}" "$MUSE_BASALT_IMAGE" config check /data/basalt_config.json
echo "basalt: $MUSE_FILE, kv $MUSE_BASALT_KV, context $MUSE_CTX"
exec "${run[@]}" --name muse "$MUSE_BASALT_IMAGE" serve --config /data/basalt_config.json
