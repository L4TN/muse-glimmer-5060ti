#!/usr/bin/env bash
# Start muse.service and wait until the OpenAI-compatible API answers.
#   MUSE_TRACE=1 ./scripts/start-muse.sh   -> glimmer profile only: one run with --glimmer-trace (round timing in the log)
set -euo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
PORT="${MUSE_PORT:-18080}"
LOG="$MUSE_HOME/bel-server.log"
if [ "${MUSE_TRACE:-0}" = "1" ]; then
  grep -q -- '--glimmer-trace' "$MUSE_HOME/muse.env" 2>/dev/null || echo 'MUSE_EXTRA="--glimmer-trace"' >> "$MUSE_HOME/muse.env"
else
  [ -f "$MUSE_HOME/muse.env" ] && sed -i '/--glimmer-trace/d' "$MUSE_HOME/muse.env"
fi
sudo systemctl restart muse.service
echo -n "waiting for http://127.0.0.1:$PORT/health "
for _ in $(seq 1 300); do
  if curl -sf "http://127.0.0.1:$PORT/health" >/dev/null; then
    echo " OK"; curl -s "http://127.0.0.1:$PORT/v1/models"; echo
    pid=$(docker inspect -f '{{.State.Pid}}' muse 2>/dev/null || true); [ -n "$pid" ] && echo "$pid" > "$MUSE_HOME/bel-server.pid"
    exit 0
  fi
  systemctl is-active --quiet muse.service || { echo " FAILED"; tail -40 "$LOG"; exit 1; }
  echo -n "."; sleep 2
done
echo " TIMEOUT"; tail -40 "$LOG"; exit 1
