#!/usr/bin/env bash
# Install muse.service (systemd) that runs scripts/muse-run.sh.
#   ./scripts/install-service.sh                 # install, no autostart
#   ./scripts/install-service.sh --enable        # install + start on boot (WSL2: when the distro boots)
#   ./scripts/install-service.sh --enable --conflicts other-llm.service
#       --conflicts: another GPU service that must not run at the same time (systemd Conflicts=).
#                    muse.service waits for it to stop, so both can use the same port.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
ENABLE=0; CONFLICTS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --enable) ENABLE=1 ;;
    --conflicts) CONFLICTS="$2"; shift ;;
    *) echo "unknown option $1"; exit 2 ;;
  esac; shift
done
[ "$(ps -p 1 -o comm=)" = "systemd" ] || { echo "systemd is not PID 1 (WSL2: set [boot] systemd=true in /etc/wsl.conf)"; exit 1; }
mkdir -p "$MUSE_HOME"

sudo tee /etc/systemd/system/muse.service >/dev/null <<EOF
[Unit]
Description=Muse Glimmer 1.5 30B (OpenAI API on port 18080)
After=docker.service network-online.target${CONFLICTS:+ $CONFLICTS}
Requires=docker.service
${CONFLICTS:+Conflicts=$CONFLICTS}

[Service]
Type=simple
User=$USER
Environment=MUSE_HOME=$MUSE_HOME
ExecStart=$REPO/scripts/muse-run.sh
ExecStop=/usr/bin/docker stop -t 20 muse
StandardOutput=append:$MUSE_HOME/bel-server.log
StandardError=append:$MUSE_HOME/bel-server.log
Restart=on-failure
RestartSec=15
TimeoutStopSec=40

[Install]
WantedBy=multi-user.target
EOF
chmod +x "$REPO"/scripts/*.sh
sudo systemctl daemon-reload
if [ "$ENABLE" = 1 ]; then sudo systemctl enable muse.service; else sudo systemctl disable muse.service >/dev/null 2>&1 || true; fi
echo "muse.service installed (enabled=$(systemctl is-enabled muse.service 2>/dev/null))${CONFLICTS:+, conflicts with $CONFLICTS}"
