#!/usr/bin/env bash
# Stop muse.service (the container is removed automatically).
set -uo pipefail
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
sudo systemctl stop muse.service && echo "muse stopped"
rm -f "$MUSE_HOME/bel-server.pid"
