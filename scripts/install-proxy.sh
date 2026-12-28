#!/usr/bin/env bash
# Install muse-proxy.service: a password in front of Muse, to use it from other machines. See DETAIL.md.
# Creates a random 64-character password in $MUSE_HOME/funnel.key the first time and keeps it afterwards.
#   ./scripts/install-proxy.sh                  # install and start, listens on 127.0.0.1:18081 only
#   ./scripts/install-proxy.sh --new-password   # replace the password; the old one stops working
#   ./scripts/install-proxy.sh --remove         # remove the service, keep the password file
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MUSE_HOME="${MUSE_HOME:-$HOME/llm-muse}"
KEY="$MUSE_HOME/funnel.key"
PORT="${MUSE_PROXY_PORT:-18081}"
UNIT=/etc/systemd/system/muse-proxy.service
case "${1:-}" in
  "") ;;
  --new-password) rm -f "$KEY" ;;
  --remove) sudo systemctl disable --now muse-proxy.service; sudo rm -f "$UNIT"; sudo systemctl daemon-reload; echo "muse-proxy.service removed"; exit 0 ;;
  *) echo "unknown option $1" >&2; exit 2 ;;
esac
mkdir -p "$MUSE_HOME"
if [ ! -s "$KEY" ]; then
  (umask 077; python3 -c 'import secrets; print(secrets.token_hex(32))' > "$KEY")
  echo "new password written to $KEY"
fi
chmod 600 "$KEY"

sudo tee "$UNIT" >/dev/null <<EOF
[Unit]
Description=Password proxy for Muse (127.0.0.1:$PORT -> 127.0.0.1:${MUSE_PORT:-18080})
After=network.target

[Service]
User=$USER
Environment="MUSE_KEY_FILE=$KEY"
Environment=MUSE_PROXY_PORT=$PORT
Environment=MUSE_PORT=${MUSE_PORT:-18080}
ExecStart=/usr/bin/python3 "$REPO/scripts/muse-proxy.py"
Restart=always
RestartSec=5
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable muse-proxy.service
sudo systemctl restart muse-proxy.service
for _ in $(seq 1 20); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/" || true)
  [ "$code" = 401 ] && { echo "OK: the proxy is on 127.0.0.1:$PORT and asks for the password"; exit 0; }
  sleep 0.5
done
echo "the proxy did not answer: journalctl -u muse-proxy.service -n 20" >&2; exit 1
